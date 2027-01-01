# Question 1's second part (issue #40): at 5 and 10 systems, whether the
# randomized Tukey HSD's per-pair power is near zero, from measures.jl's
# output at alpha. See README.md.

using ArgParse
using CSV
using DataFrames
using Logging

include("Power.jl")
using .Power

function parse_cli(args)
    s = ArgParseSettings(
        description = "Whether the randomized Tukey HSD's per-pair power " *
                      "is near zero at 5 and 10 systems.",
    )
    @add_arg_table! s begin
        "--measures"
        help = "measures.csv written by measures.jl at alpha"
        required = true
        arg_type = String

        "--margin"
        help = "Monte Carlo errors the power must exceed the floor by"
        required = true
        arg_type = Float64

        "--power"
        help = "The power floor"
        required = true
        arg_type = Float64

        "--max-step"
        help = "Largest effect step looked at"
        required = true
        arg_type = Float64
    end

    return parse_args(args, s)
end

"""Question 1's second part, by cell size at 5 and 10 systems: the
largest per-pair power, the steps above the power floor by more than
the margin, and whether the paper's claim holds: it does unless two
adjacent steps are above."""
function near_zero(
    measures::DataFrame,
    margin::Real,
    power::Real,
    max_step::Real,
)
    tukey = filter(
        x -> x.test == "Tukey" &&
             x.measure == "per_pair" &&
             ismissing(x.distance) &&
             x.systems in (5, 10) &&
             judged_step(x.step, max_step),
        measures,
    )
    # Needed: adjacent steps are compared, so they must be in order.
    sort!(tukey, :step)

    # Sorted: groupby's order of groups is otherwise unspecified.
    return combine(groupby(tukey, cell_columns(); sort = true)) do x
        above = map(eachrow(x)) do y
            y.mean - power > margin * y.mc_error
        end
        holds = !adjacent(identity, above)
        (largest = maximum(x.mean), steps_above = count(above), holds = holds)
    end
end

"""Each cell size's answer."""
function report(zero::DataFrame)
    for row in eachrow(zero)
        @info(
            "per-pair power near zero",
            row.systems,
            row.topics,
            row.largest,
            row.holds,
        )
    end

    return nothing
end

function main(parsed::AbstractDict)
    measures = read_table(parsed["measures"])
    zero = near_zero(
        measures,
        parsed["margin"],
        parsed["power"],
        parsed["max-step"],
    )
    CSV.write(stdout, zero)

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        report(zero)
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
