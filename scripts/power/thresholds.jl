# Each procedure's calibrated threshold in each cell size, from the
# simulations at step 0 of a run (run B, issue #39). See README.md.

using ArgParse
using CSV
using DataFrames
using Logging
using Statistics

include("procedures.jl")
include("records.jl")
include("calibration.jl")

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
