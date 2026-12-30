# Judge the randomized Tukey HSD against its competitors from
# measures.jl's output, by the rules of README section 8 (issues #39 and
# #40). See README.md.

using ArgParse
using CSV
using DataFrames
using Logging
using Statistics

function parse_cli(args)
    s = ArgParseSettings(description = "Judge the comparisons.")
    @add_arg_table! s begin
        "--measures"
        help = "measures.csv written by measures.jl"
        required = true
        arg_type = String

        "--comparisons"
        help = "comparisons.csv written by measures.jl"
        required = true
        arg_type = String

        "--margin"
        help = "Monte Carlo errors a difference must exceed"
        required = true
        arg_type = Float64

        "--power"
        help = "A comparison counts where either power exceeds this"
        required = true
        arg_type = Float64

        "--ceiling"
        help = "A comparison is left out where both powers exceed this"
        required = true
        arg_type = Float64

        "--max-step"
        help = "Largest effect step judged"
        required = true
        arg_type = Float64

        "--thresholds"
        help = "thresholds.csv, if the measures are at its thresholds"
        arg_type = String
    end

    return parse_args(args, s)
end

"""below, above or level by the margin; left out below the power floor
or above the ceiling."""
function classify(row::DataFrameRow, margin::Real, power::Real, ceiling::Real)
    if max(row.tukey, row.other) <= power
        return "not counted"
    elseif min(row.tukey, row.other) > ceiling
        return "left out"
    end

    bound = margin * row.mc_error
    if row.difference < -bound
        return "below"
    elseif row.difference > bound
        return "above"
    end

    return "level"
end

"""Whether some two adjacent steps both satisfy f."""
function adjacent(f, classes::AbstractVector)
    for i in 1:(length(classes) - 1)
        if f(classes[i]) && f(classes[i + 1])
            return true
        end
    end

    return false
end

"""The average difference over the steps that count (below, level or
above), and its Monte Carlo error: the square root of the sum of the
steps' squared errors over their number, the steps being separate
simulations. A descriptive summary that decides nothing (README section
8); missing where no step counts."""
function average(steps::AbstractDataFrame)
    counted = filter(x -> x.class in ("below", "level", "above"), steps)
    k = nrow(counted)
    if k == 0
        average = average_error = missing
    else
        average = mean(counted.difference)
        average_error = sqrt(sum(counted.mc_error .^ 2)) / k
    end

    return (average=average, average_error=average_error)
end

"""The verdict over one measure, competitor and cell size's steps, in
order: overturned if two adjacent steps are above; holds if no two
adjacent steps are level or above; mixed otherwise; not judged if no
step was counted."""
function verdict(classes::AbstractVector{String})
    counted = filter(x -> x in ("below", "level", "above"), classes)
    if isempty(counted)
        return "not judged"
    elseif adjacent(x -> x == "above", classes)
        return "overturned"
    elseif !adjacent(x -> x in ("level", "above"), classes)
        return "holds"
    end

    return "mixed"
end

function judge_comparisons(
    comparisons::DataFrame,
    margin::Real,
    power::Real,
    ceiling::Real,
    max_step::Real,
)
    judged = filter(
        x -> 0 < x.step <= max_step + 1e-9 &&
             x.measure in ("any", "per_pair") &&
             ismissing(x.distance),
        comparisons,
    )
    judged.class = [
        classify(x, margin, power, ceiling) for x in eachrow(judged)
    ]
    # Needed: a verdict looks at adjacent steps, so each comparison's
    # steps must be in order.
    sort!(judged, :step)

    keys = [:measure, :competitor, :systems, :topics]
    verdicts = combine(groupby(judged, keys)) do x
        (
            below = count(==("below"), x.class),
            level = count(==("level"), x.class),
            above = count(==("above"), x.class),
            left_out = count(==("left out"), x.class),
            not_counted = count(==("not counted"), x.class),
            verdict = verdict(x.class),
            average(x)...,
        )
    end

    return verdicts
end

"""Question 1's second part: at 5 and 10 systems, whether the randomized
Tukey HSD's per-pair power is above the power floor by more than the
margin at two adjacent steps."""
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
             0 < x.step <= max_step + 1e-9,
        measures,
    )
    # Needed: adjacent steps are compared, so they must be in order.
    sort!(tukey, :step)

    return combine(groupby(tukey, [:systems, :topics])) do x
        above = [y.mean - power > margin * y.mc_error for y in eachrow(x)]
        holds = !adjacent(identity, above)
        (largest = maximum(x.mean), steps_above = count(above), holds = holds)
    end
end

"""The calibration's rules on the verdicts (README section 8, "The
calibration"): where the randomized Tukey HSD or the competitor is not
calibratable in a cell size, the verdict is "not calibratable"; where
either achieves an FWER below the floor, it is "below floor", its counts
reported but deciding nothing."""
function calibrate!(verdicts::DataFrame, thresholds::DataFrame)
    status = Dict(
        (row.test, row.systems, row.topics) => row.status for
        row in eachrow(thresholds)
    )
    for row in eachrow(verdicts)
        both = [
            status[(x, row.systems, row.topics)] for
            x in ("Tukey", row.competitor)
        ]
        if "not calibratable" in both
            row.verdict = "not calibratable"
        elseif "below floor" in both
            row.verdict = "below floor"
        end
    end

    return verdicts
end

"""The calibration's check: each procedure's FWER at its threshold in
this run, against the FWER it achieved in the run it was calibrated on,
within `margin` errors of their difference, using both runs' errors."""
function check_calibration(
    measures::DataFrame,
    thresholds::DataFrame,
    margin::Real,
)
    here = filter(x -> x.measure == "fwer", measures)

    checked = innerjoin(
        select(here, :systems, :topics, :test, :mean, :mc_error),
        dropmissing(thresholds, :threshold),
        on = [:systems, :topics, :test],
        renamecols = "_here" => "_there",
    )
    checked = transform(
        checked,
        [:mean_here, :fwer_there] => ((m, f) -> m .- f) => :difference,
        [:mc_error_here, :mc_error_there] =>
        ByRow((e1, e2) -> margin * sqrt(e1^2 + e2^2)) => :bound,
    )
    checked = transform(
        checked,
        [:difference, :bound] => ByRow((d, b) -> abs(d) <= b) => :passes,
    )

    return checked
end

function main(parsed::AbstractDict)
    measures = DataFrame(CSV.File(parsed["measures"]))
    comparisons = DataFrame(CSV.File(parsed["comparisons"]))
    margin = parsed["margin"]
    power = parsed["power"]
    max_step = parsed["max-step"]

    verdicts = judge_comparisons(
        comparisons,
        margin,
        power,
        parsed["ceiling"],
        max_step,
    )
    checked = nothing
    if !isnothing(parsed["thresholds"])
        thresholds = DataFrame(CSV.File(parsed["thresholds"]))
        calibrate!(verdicts, thresholds)
        checked = check_calibration(measures, thresholds, margin)
    end
    CSV.write(stdout, verdicts)

    zero = near_zero(measures, margin, power, max_step)
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        for row in eachrow(combine(groupby(verdicts, :verdict), nrow => :n))
            @info "verdict $(row.verdict): $(row.n)"
        end
        for row in eachrow(zero)
            @info(
                "per-pair power near zero",
                row.systems,
                row.topics,
                row.largest,
                row.holds,
            )
        end
        if !isnothing(checked)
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
        end
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
