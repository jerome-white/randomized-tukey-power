# The calibrated thresholds' own uncertainty, by a bootstrap of the run
# they are calibrated on (run B), as the variance of each comparison's
# difference in the measured run (run A) over resampled thresholds
# (issue #71). See README.md.

using ArgParse
using CSV
using DataFrames
using Logging
using Random
using Statistics

include("procedures.jl")
include("records.jl")
include("calibration.jl")

function parse_cli(args)
    s = ArgParseSettings(
        description = "Bootstrap the calibrated thresholds' uncertainty.",
    )
    @add_arg_table! s begin
        "--run"
        help = "Folder of the measured run, with records/ and tukey/"
        required = true
        arg_type = String

        "--calibration"
        help = "Folder of the run the thresholds are calibrated on"
        required = true
        arg_type = String

        "--level"
        help = "Largest FWER a threshold may give"
        required = true
        arg_type = Float64

        "--resamples"
        help = "Number of resamples of the calibration run"
        required = true
        arg_type = Int

        "--seed"
        help = "Seed of the resampling"
        required = true
        arg_type = Int

        "--output"
        help = "File to write each step's variance to, as CSV"
        required = true
        arg_type = String

        "--covariance"
        help = "File to write the covariances between steps to, as CSV"
        required = true
        arg_type = String
    end

    return parse_args(args, s)
end

"""The procedures compared: the randomized Tukey HSD and its
competitors."""
compared() = ("Tukey", competitors()...)

"""One procedure's adjusted p-values in one record file, over all its
simulations and pairs, and each simulation's smallest, both sorted, so
that the share at or below a threshold is a search."""
struct Rejections
    pooled::Vector{Float64}
    smallest::Vector{Float64}
end

"""One record file of the measured run, at a step above 0: its cell and
the compared procedures' p-values."""
struct FileRejections
    systems::Int
    topics::Int
    step::Float64
    procedures::Dict{String,Rejections}
end

"""The compared procedures' adjusted p-values in one record file of the
measured run; nothing at step 0, where there is no power."""
function rejections_file(run::AbstractString, file::AbstractString)
    pooled = Dict(x => Float64[] for x in compared())
    smallest = Dict(x => Float64[] for x in compared())
    cell = nothing
    each_simulation(run, file) do record, library
        if isnothing(cell)
            cell = (
                systems = length(record["scores"]),
                topics = length(record["topics"]),
                step = record["step"],
            )
        end
        if record["step"] > 0
            pairs = collect(keys(record["pvalues"]["ttest"]))
            for p in filter(x -> x.name in compared(), procedures())
                values = adjusted(p, raw_pvalues(p, record, library, pairs))
                append!(pooled[p.name], values)
                push!(smallest[p.name], minimum(values))
            end
        end
    end
    if isnothing(cell) || cell.step == 0
        return nothing
    end

    # Sorted, so that a share at or below a threshold is a search.
    sets = Dict{String,Rejections}()
    for x in compared()
        sets[x] = Rejections(sort(pooled[x]), sort(smallest[x]))
    end

    return FileRejections(cell.systems, cell.topics, cell.step, sets)
end

"""The share of a sorted vector at or below `t`."""
function share(sorted::Vector{Float64}, t::Real)
    return searchsortedlast(sorted, t) / length(sorted)
end

"""A procedure's power in one file at threshold `t`: any-pair power, the
share of simulations whose smallest adjusted p-value is at most `t`; or
per-pair power, the mean share of pairs rejected, which is the share of
all its adjusted p-values at most `t`, since every simulation of a file
has the same pairs."""
function power(r::Rejections, measure::AbstractString, t::Real)
    rejected = measure == "any" ? r.smallest : r.pooled

    return share(rejected, t)
end

"""Each compared procedure's threshold in one cell size, from the
simulations `rows` of the calibration run: -Inf where it is not
calibratable, so that it rejects nothing."""
function thresholds(wide::DataFrame, rows::AbstractVector, level::Real)
    limits = Dict{String,Float64}()
    for x in compared()
        limits[x] = coalesce(calibrated(wide[rows, x], level), -Inf)
    end

    return limits
end

"""The calibration run, one table per cell size: a row per simulation,
a column per compared procedure, none missing; and the cell sizes,
sorted, so that the resamples draw from them in the same order on every
machine."""
struct Calibration
    tables::Dict{Tuple{Int,Int},DataFrame}
    cells::Vector{Tuple{Int,Int}}
end

"""Each compared procedure's threshold in each cell size."""
const Limits = Dict{Tuple{Int,Int},Dict{String,Float64}}

"""The calibration run's smallest adjusted p-values at step 0, by cell
size."""
function read_calibration(run::AbstractString)
    files = record_files(run)
    parts = Vector{DataFrame}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        parts[i] = smallest_file(run, files[i])
    end
    smallest = filter(x -> x.test in compared(), reduce(vcat, parts))

    tables = Dict{Tuple{Int,Int},DataFrame}()
    for (key, cell) in pairs(groupby(smallest, [:systems, :topics]))
        table = unstack(cell, :simulation, :test, :smallest)
        tables[(key.systems, key.topics)] = disallowmissing(table)
    end
    # Sorted, so that the resamples draw from the cell sizes in the same
    # order on every machine.
    cells = sort(collect(keys(tables)))

    return Calibration(tables, cells)
end

"""The measured run in memory: each record file above step 0."""
function read_measured(run::AbstractString)
    files = record_files(run)
    loaded = Vector{Union{FileRejections,Nothing}}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        loaded[i] = rejections_file(run, files[i])
    end

    return filter(!isnothing, loaded)
end

"""Every cell size's thresholds from all of the calibration run."""
function full_thresholds(calibration::Calibration, level::Real)
    limits = Limits()
    for x in calibration.cells
        table = calibration.tables[x]
        limits[x] = thresholds(table, 1:nrow(table), level)
    end

    return limits
end

"""Every cell size's thresholds from one resample of the calibration
run's simulations, drawn cell size by cell size in sorted order."""
function resample(calibration::Calibration, rng::AbstractRNG, level::Real)
    limits = Limits()
    for x in calibration.cells
        table = calibration.tables[x]
        n = nrow(table)
        limits[x] = thresholds(table, rand(rng, 1:n, n), level)
    end

    return limits
end

"""The randomized Tukey HSD's difference in power with `competitor` in
one file, at one set of thresholds."""
function difference(
    file::FileRejections,
    measure::AbstractString,
    competitor::AbstractString,
    limit::AbstractDict,
)
    tukey = power(file.procedures["Tukey"], measure, limit["Tukey"])
    other = power(file.procedures[competitor], measure, limit[competitor])

    return tukey - other
end

"""Each comparison's difference at every step: at the thresholds from
all of the calibration run, and in each resample."""
function step_differences(
    measured::AbstractVector,
    full::Limits,
    resampled::Vector{Limits},
)
    rows = NamedTuple[]
    for file in measured
        cell = (file.systems, file.topics)
        for measure in ("any", "per_pair")
            for competitor in competitors()
                resamples = map(resampled) do x
                    difference(file, measure, competitor, x[cell])
                end
                push!(
                    rows,
                    (
                        competitor = competitor,
                        systems = file.systems,
                        topics = file.topics,
                        step = file.step,
                        measure = measure,
                        difference = difference(
                            file,
                            measure,
                            competitor,
                            full[cell],
                        ),
                        resamples = resamples,
                    ),
                )
            end
        end
    end

    return DataFrame(rows)
end

"""Each step's difference and its variance over the resamples."""
function variances(steps::DataFrame)
    with_variance = transform(
        steps,
        :resamples => ByRow(var) => :threshold_variance,
    )

    return select(with_variance, Not(:resamples))
end

"""The covariance over the resamples between the differences at every
two steps of each comparison, one line per pair of steps, the smaller
step first; each step's variance is in the other output."""
function covariances(steps::DataFrame)
    comparison = [:competitor, :systems, :topics, :measure]

    return combine(groupby(steps, comparison)) do x
        (first, second, values) = (Float64[], Float64[], Float64[])
        for i in 1:nrow(x)
            for j in (i + 1):nrow(x)
                (a, b) = minmax(x.step[i], x.step[j])
                push!(first, a)
                push!(second, b)
                push!(values, cov(x.resamples[i], x.resamples[j]))
            end
        end
        (step = first, other_step = second, covariance = values)
    end
end

"""How many cell sizes, files and resamples, and how often a procedure
was not calibratable in a resample."""
function report(
    calibration::Calibration,
    measured::AbstractVector,
    resampled::Vector{Limits},
)
    @info(
        "bootstrap",
        cells = length(calibration.cells),
        files = length(measured),
        resamples = length(resampled),
    )
    for cell in calibration.cells
        for test in compared()
            n = count(x -> x[cell][test] == -Inf, resampled)
            if n > 0
                @info "not calibratable in $n resamples" cell test
            end
        end
    end

    return nothing
end

function main(parsed::AbstractDict)
    level = parsed["level"]
    calibration = read_calibration(parsed["calibration"])
    measured = read_measured(parsed["run"])

    full = full_thresholds(calibration, level)
    rng = Xoshiro(parsed["seed"])
    resampled = map(1:parsed["resamples"]) do _
        resample(calibration, rng, level)
    end

    steps = step_differences(measured, full, resampled)
    CSV.write(parsed["output"], variances(steps))
    CSV.write(parsed["covariance"], covariances(steps))

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        report(calibration, measured, resampled)
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
