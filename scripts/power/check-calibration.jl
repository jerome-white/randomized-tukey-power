# The calibration's check (README section 8): each procedure's FWER at
# its calibrated threshold in the measured run against the FWER it
# achieved in the run it was calibrated on (issue #39). See README.md.

using ArgParse
using CSV
using DataFrames
using LinearAlgebra
using Logging

include("Power.jl")
using .Power

function parse_cli(args)
    s = ArgParseSettings(description = "Check the calibrated thresholds.")
    @add_arg_table! s begin
        "--measures"
        help = "measures.csv written by measures.jl at the thresholds"
        required = true
        arg_type = String

        "--thresholds"
        help = "thresholds.csv written by thresholds.jl"
        required = true
        arg_type = String

        "--margin"
        help = "Errors of their difference the two FWERs may differ by"
        required = true
        arg_type = Float64
    end

    return parse_args(args, s)
end

"""Each calibrated procedure's FWER at its threshold in the measured run
(here) and in the calibration run (there), their difference, the bound
(the margin times both runs' errors), and whether it passes."""
function check(measures::DataFrame, t::Calibrated, margin::Real)
    here = filter(x -> x.measure == "fwer", measures)

    checked = innerjoin(
        select(here, cell_columns()..., :test, :mean, :mc_error),
        dropmissing(t.table, :threshold),
        on = [cell_columns()..., :test],
        renamecols = "_here" => "_there",
    )
    checked = transform(
        checked,
        [:mean_here, :fwer_there] => ((x, y) -> x .- y) => :difference,
        [:mc_error_here, :mc_error_there] =>
            ByRow((x, y) -> margin * norm((x, y))) => :bound,
    )

    return transform(
        checked,
        [:difference, :bound] => ByRow((x, y) -> abs(x) <= y) => :passes,
    )
end

"""The check's tally and each failure. A failure is reported; it does
not stop the analysis."""
function report(checked::DataFrame)
    n = count(checked.passes)
    @info "calibration check: $n of $(nrow(checked)) pass"
    for row in eachrow(filter(x -> !x.passes, checked))
        @info(
            "calibration check fails",
            row.systems,
            row.topics,
            row.test,
            row.mean_here,
            row.fwer_there,
            row.bound,
        )
    end

    return nothing
end

function main(parsed::AbstractDict)
    measures = read_table(parsed["measures"])
    t = load(Calibrated, parsed["thresholds"])
    checked = check(measures, t, parsed["margin"])
    CSV.write(stdout, checked)

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        report(checked)
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
