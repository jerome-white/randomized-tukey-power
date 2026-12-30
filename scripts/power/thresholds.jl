# Each procedure's calibrated threshold in each cell size, from the
# simulations at step 0 of a run (run B, issue #39). See README.md.

using ArgParse
using CSV
using DataFrames
using Logging
using Statistics

include("procedures.jl")
include("records.jl")

function parse_cli(args)
    s = ArgParseSettings(
        description = "Calibrate each procedure's threshold at step 0.",
    )
    @add_arg_table! s begin
        "--run"
        help = "Folder of a run with records/ and tukey/"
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

        "--output"
        help = "File to write the thresholds to, as CSV"
        required = true
        arg_type = String
    end

    return parse_args(args, s)
end

"""Each procedure's smallest adjusted p-value in each simulation at step
0 of one record file, with the file's cell size; nothing if the file
holds no simulation at step 0."""
function smallest_file(run::AbstractString, file::AbstractString)
    rows = NamedTuple[]
    each_simulation(run, file) do record, library
        if record["step"] == 0
            pairs = collect(keys(record["pvalues"]["ttest"]))
            for p in procedures()
                raw = raw_pvalues(p, record, library, pairs)
                push!(
                    rows,
                    (
                        systems = length(record["scores"]),
                        topics = length(record["topics"]),
                        test = p.name,
                        smallest = minimum(adjusted(p, raw)),
                    ),
                )
            end
        end
    end

    return DataFrame(rows)
end

"""The largest observed value of `smallest` at which the share of
simulations with a smallest adjusted p-value at most that value is at
most `level`; missing if there is none. Ties are why the share is taken
at observed values, not at a quantile (README section 8)."""
function calibrated(smallest::AbstractVector{<:Real}, level::Real)
    # searchsortedlast counts the simulations at or below a value, and
    # needs the values sorted.
    sorted = sort(smallest)
    threshold = missing
    for v in unique(sorted)
        if searchsortedlast(sorted, v) / length(sorted) > level
            break
        end
        threshold = v
    end

    return threshold
end

"""One procedure's threshold in one cell size, the FWER it achieves and
that FWER's Monte Carlo error, and the plan's status: calibrated, below
the floor (not at equal achieved error), or not calibratable."""
function threshold_row(smallest::AbstractVector, level::Real, floor::Real)
    n = length(smallest)
    threshold = calibrated(smallest, level)
    if ismissing(threshold)
        return (
            n = n,
            threshold = missing,
            fwer = missing,
            mc_error = missing,
            status = "not calibratable",
        )
    end

    rejected = smallest .<= threshold
    fwer = mean(rejected)
    status = if fwer < floor
        "below floor"
    else
        "calibrated"
    end

    return (
        n = n,
        threshold = threshold,
        fwer = fwer,
        mc_error = std(rejected) / sqrt(n),
        status = status,
    )
end

function main(parsed::AbstractDict)
    run = parsed["run"]
    files = record_files(run)
    parts = Vector{DataFrame}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        parts[i] = smallest_file(run, files[i])
    end
    smallest = reduce(vcat, parts)

    thresholds = combine(
        groupby(smallest, [:systems, :topics, :test]),
        :smallest =>
            (x -> threshold_row(x, parsed["level"], parsed["floor"])) =>
                AsTable,
    )
    CSV.write(parsed["output"], thresholds)

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info "$(length(files)) files; $(nrow(smallest)) values at step 0"
        for row in eachrow(combine(groupby(thresholds, :status), nrow => :n))
            @info "$(row.status): $(row.n)"
        end
        for row in eachrow(thresholds)
            if row.status != "calibrated"
                @info(row.status, row.systems, row.topics, row.test, row.fwer)
            end
        end
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
