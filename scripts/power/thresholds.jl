# Each procedure's calibrated threshold in each cell size, from the
# simulations at step 0 of a run (run B, issue #39). See README.md.

using ArgParse
using CSV
using DataFrames
using Logging
using Statistics

include("Power.jl")
using .Power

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

"""Each procedure's threshold in each cell size of the calibration run,
a line each, the cell sizes in order."""
function threshold_table(calibration::Calibration, level::Real, floor::Real)
    rows = NamedTuple[]
    for cell in calibration.cells
        table = calibration.tables[cell]
        for test in names(table)
            push!(
                rows,
                (
                    columns(cell)...,
                    test = test,
                    threshold_row(table[!, test], level, floor)...,
                ),
            )
        end
    end

    return DataFrame(rows)
end

"""The tally of the statuses, and each procedure not calibrated."""
function report(calibration::Calibration, thresholds::DataFrame)
    tables = values(calibration.tables)
    n = sum(x -> nrow(x) * ncol(x), tables)
    @info "$(length(tables)) cell sizes; $n values at step 0"
    for row in eachrow(combine(groupby(thresholds, :status), nrow => :n))
        @info "$(row.status): $(row.n)"
    end
    for row in eachrow(filter(x -> x.status != "calibrated", thresholds))
        @info(
            row.status,
            row.metric,
            row.systems,
            row.topics,
            row.test,
            row.fwer,
        )
    end

    return nothing
end

function main(parsed::AbstractDict)
    calibration = load(Calibration, parsed["run"])
    thresholds = threshold_table(calibration, parsed["level"], parsed["floor"])
    CSV.write(parsed["output"], thresholds)

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        report(calibration, thresholds)
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
