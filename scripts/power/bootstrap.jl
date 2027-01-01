# The calibrated thresholds' own uncertainty, by a bootstrap of the run
# they are calibrated on (run B), as the variance of each comparison's
# difference in the measured run (run A) over resampled thresholds, and
# the covariances between steps (issue #71). See README.md.

using ArgParse
using CSV
using DataFrames
using Logging
using Random
using Statistics

include("Power.jl")
using .Power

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

        "--floor"
        help = "Achieved FWER below which a test is not at equal error"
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
compared() = ["Tukey", competitors()...]

"""The measures compared."""
measures() = ("any", "per_pair")

"""The thresholds of a calibration, by the plan's rule, as thresholds.jl
takes them."""
function calibrate(calibration::Calibration, level::Real, floor::Real)
    return Calibrated(threshold_table(calibration, level, floor))
end

"""One resample of the calibration run: its simulations drawn with
replacement within each cell size, all procedures together, cell size by
cell size in sorted order."""
function resample(calibration::Calibration, rng::AbstractRNG)
    tables = Dict{Cell,DataFrame}()
    for cell in calibration.cells
        n = nrow(calibration.tables[cell])
        tables[cell] = calibration.tables[cell][rand(rng, 1:n, n), :]
    end

    return Calibration(tables, calibration.cells)
end

"""Each compared procedure's mean power in one file at thresholds `t`,
by procedure and measure."""
function mean_powers(s::Simulations, t::Thresholds)
    powers = Dict{Tuple{String,String},Float64}()
    for test in compared()
        r = rejected(s, test, t)
        for measure in measures()
            powers[(test, measure)] = mean(per_simulation(r, measure))
        end
    end

    return powers
end

"""The randomized Tukey HSD's difference in mean power with a
competitor."""
function difference(powers::AbstractDict, competitor::String, measure::String)
    return powers[("Tukey", measure)] - powers[(competitor, measure)]
end

"""One file's differences, a row per competitor and measure: at the
full-sample thresholds, and in each resample."""
function file_differences(
    s::Simulations,
    full::Calibrated,
    resampled::Vector{Calibrated},
)
    at_full = mean_powers(s, full)
    at_resamples = map(x -> mean_powers(s, x), resampled)
    rows = NamedTuple[]
    for measure in measures()
        for competitor in competitors()
            resamples = map(at_resamples) do x
                difference(x, competitor, measure)
            end
            push!(
                rows,
                (
                    competitor = competitor,
                    columns(s.cell)...,
                    step = s.step,
                    measure = measure,
                    difference = difference(at_full, competitor, measure),
                    resamples = resamples,
                ),
            )
        end
    end

    return DataFrame(rows)
end

"""Each comparison's difference at every step of the measured run above
step 0: at the thresholds from all of the calibration run, and in each
resample."""
function step_differences(
    run::AbstractString,
    full::Calibrated,
    resampled::Vector{Calibrated},
)
    files = record_files(run)
    parts = Vector{Union{DataFrame,Nothing}}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        s = load(Simulations, run, files[i], compared())
        parts[i] = s.step > 0 ? file_differences(s, full, resampled) : nothing
    end

    return reduce(vcat, filter(!isnothing, parts))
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
    comparison = [:competitor, cell_columns()..., :measure]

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

"""How many cell sizes, comparisons and resamples, and how often a
procedure was not calibratable in a resample."""
function report(
    calibration::Calibration,
    steps::DataFrame,
    resampled::Vector{Calibrated},
)
    @info(
        "bootstrap",
        cells = length(calibration.cells),
        steps = nrow(steps),
        resamples = length(resampled),
    )
    for cell in calibration.cells
        for test in compared()
            n = count(x -> limit(x, cell, test) == -Inf, resampled)
            if n > 0
                @info "not calibratable in $n resamples" cell test
            end
        end
    end

    return nothing
end

function main(parsed::AbstractDict)
    (level, floor) = (parsed["level"], parsed["floor"])
    calibration = load(Calibration, parsed["calibration"], compared())

    full = calibrate(calibration, level, floor)
    rng = Xoshiro(parsed["seed"])
    resampled = map(1:parsed["resamples"]) do _
        calibrate(resample(calibration, rng), level, floor)
    end

    steps = step_differences(parsed["run"], full, resampled)
    CSV.write(parsed["output"], variances(steps))
    CSV.write(parsed["covariance"], covariances(steps))

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        report(calibration, steps, resampled)
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
