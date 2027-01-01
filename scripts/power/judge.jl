# Judge the randomized Tukey HSD against its competitors from
# measures.jl's output, by the rules of README section 8 (issues #39 and
# #40). See README.md.

using ArgParse
using CSV
using DataFrames
using LinearAlgebra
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

        "--bootstrap"
        help = "bootstrap.csv, to add the thresholds' uncertainty"
        arg_type = String

        "--covariance"
        help = "The bootstrap's covariances between steps; with --bootstrap"
        arg_type = String
    end

    return parse_args(args, s)
end

"""The plan's rules (README section 8): the Monte Carlo errors a
difference must exceed, the power floor and ceiling, and the largest
step judged."""
struct Rules
    margin::Float64
    power::Float64
    ceiling::Float64
    max_step::Float64
end

"""The bootstrap of the calibrated thresholds, from bootstrap.jl: each
step's variance, with the difference at the full-sample thresholds, and
the covariances between steps. The two always come together."""
struct Bootstrap
    variances::DataFrame
    covariances::DataFrame
end

"""A CSV file as a data frame; nothing for an option not given."""
read_table(path::AbstractString) = DataFrame(CSV.File(path))
read_table(path::Nothing) = nothing

"""The bootstrap from its two files; nothing if neither is given, and an
error if only one is."""
function read_bootstrap(variances::AbstractString, covariances::AbstractString)
    return Bootstrap(read_table(variances), read_table(covariances))
end
read_bootstrap(variances::Nothing, covariances::Nothing) = nothing
function read_bootstrap(variances, covariances)
    throw(ArgumentError("--bootstrap and --covariance go together"))
end

"""Whether a step is judged: above 0 and at most the largest step."""
judged_step(step::Real, rules::Rules) = 0 < step <= rules.max_step + 1e-9

"""below, above or level by the margin; left out below the power floor
or above the ceiling."""
function classify(row::NamedTuple, rules::Rules)
    if max(row.tukey, row.other) <= rules.power
        return "not counted"
    elseif min(row.tukey, row.other) > rules.ceiling
        return "left out"
    end

    bound = rules.margin * row.mc_error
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

"""The steps of one comparison that count: below, level or above."""
function counted(steps::AbstractDataFrame)
    return filter(x -> x.class in ("below", "level", "above"), steps)
end

"""The average difference over the steps that count, and its Monte
Carlo error: the square root of the sum of the steps' squared errors
over their number, the steps being separate simulations. A descriptive
summary that decides nothing (README section 8); missing where no step
counts."""
function average(steps::AbstractDataFrame, bootstrap::Nothing)
    counting = counted(steps)
    k = nrow(counting)
    if k == 0
        average = average_error = missing
    else
        average = mean(counting.difference)
        average_error = norm(counting.mc_error) / k
    end

    return (average=average, average_error=average_error)
end

"""The average difference over the steps that count, and its error with
the bootstrap: the square root of the sum of the steps' squared paired
errors plus the sum of the bootstrap's covariances over every pair of
counted steps, each step's variance included, over their number. The
bootstrap's part is shared by the steps, since they share each
resample's thresholds (README section 8)."""
function average(steps::AbstractDataFrame, bootstrap::Bootstrap)
    counting = counted(steps)
    k = nrow(counting)
    if k == 0
        average = average_error = missing
    else
        key = first(counting)
        shared = Set(counting.step)
        between = filter(
            x -> x.competitor == key.competitor &&
                 x.systems == key.systems &&
                 x.topics == key.topics &&
                 x.measure == key.measure &&
                 x.step in shared &&
                 x.other_step in shared,
            bootstrap.covariances,
        )
        # Each pair of steps is listed once, so it counts twice.
        threshold =
            sum(counting.threshold_variance) +
            2 * sum(between.covariance; init = 0.0)

        average = mean(counting.difference)
        paired = norm(counting.paired_error)
        average_error = norm((paired, sqrt(max(threshold, 0.0)))) / k
    end

    return (average=average, average_error=average_error)
end

"""The verdict over one measure, competitor and cell size's steps, in
order: overturned if two adjacent steps are above; holds if no two
adjacent steps are level or above; mixed otherwise; not judged if no
step was counted."""
function verdict(classes::AbstractVector{String})
    counted = filter(x -> x in ("below", "level", "above"), classes)
    return if isempty(counted)
        "not judged"
    elseif adjacent(x -> x == "above", classes)
        "overturned"
    elseif !adjacent(x -> x in ("level", "above"), classes)
        "holds"
    else
        "mixed"
    end
end

"""The comparisons as they are, without a bootstrap."""
with_bootstrap(judged::DataFrame, bootstrap::Nothing) = judged

"""The comparisons with the thresholds' own uncertainty, from
bootstrap.jl, added to each error: the total error is the root sum of
squares of the paired error and the bootstrap's standard deviation
(README section 8, "The calibration"). Every comparison must have its
bootstrap, made at the same thresholds: the bootstrap's difference at
the full-sample thresholds must be the comparison's own."""
function with_bootstrap(judged::DataFrame, bootstrap::Bootstrap)
    joined = innerjoin(
        judged,
        rename(bootstrap.variances, :difference => :bootstrap_difference),
        on = [:competitor, :metric, :systems, :topics, :step, :measure],
        order = :left,
    )
    if nrow(joined) != nrow(judged)
        throw(ErrorException("comparisons without a bootstrap"))
    end
    gap = maximum(abs.(joined.difference .- joined.bootstrap_difference))
    if gap > 1e-12
        throw(ErrorException("bootstrap at other thresholds: gap $gap"))
    end

    joined = transform(
        joined,
        :mc_error => :paired_error,
        [:mc_error, :threshold_variance] =>
            ByRow((x, y) -> norm((x, sqrt(y)))) => :mc_error,
    )

    return select(joined, Not(:bootstrap_difference))
end

"""The verdict of each measure, competitor and cell size, with its
counts and average difference."""
function judge_comparisons(
    comparisons::DataFrame,
    bootstrap::Union{Bootstrap,Nothing},
    rules::Rules,
)
    judged = filter(
        x -> judged_step(x.step, rules) &&
             x.measure in ("any", "per_pair") &&
             ismissing(x.distance),
        comparisons,
    )
    judged = with_bootstrap(judged, bootstrap)
    judged = transform(
        judged,
        AsTable([:tukey, :other, :difference, :mc_error]) =>
            ByRow(x -> classify(x, rules)) => :class,
    )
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
            average(x, bootstrap)...,
        )
    end

    return verdicts
end

"""Question 1's second part: at 5 and 10 systems, whether the randomized
Tukey HSD's per-pair power is above the power floor by more than the
margin at two adjacent steps."""
function near_zero(measures::DataFrame, rules::Rules)
    tukey = filter(
        x -> x.test == "Tukey" &&
             x.measure == "per_pair" &&
             ismissing(x.distance) &&
             x.systems in (5, 10) &&
             judged_step(x.step, rules),
        measures,
    )
    # Needed: adjacent steps are compared, so they must be in order.
    sort!(tukey, :step)

    return combine(groupby(tukey, [:systems, :topics])) do x
        above = map(eachrow(x)) do y
            y.mean - rules.power > rules.margin * y.mc_error
        end
        holds = !adjacent(identity, above)
        (largest = maximum(x.mean), steps_above = count(above), holds = holds)
    end
end

"""A verdict under the calibration's rules (README section 8, "The
calibration"), given the statuses of the randomized Tukey HSD and the
competitor: "not calibratable" if either is, "below floor" if either
achieves an FWER below the floor, its counts reported but deciding
nothing, and the verdict otherwise."""
function calibrated(
    verdict::AbstractString,
    tukey::AbstractString,
    other::AbstractString,
)
    statuses = (tukey, other)
    if "not calibratable" in statuses
        return "not calibratable"
    elseif "below floor" in statuses
        return "below floor"
    end

    return verdict
end

"""The verdicts as they are, at alpha."""
calibrate(verdicts::DataFrame, thresholds::Nothing) = verdicts

"""The verdicts under the calibration's rules, from each procedure's
status in thresholds.csv."""
function calibrate(verdicts::DataFrame, thresholds::DataFrame)
    cell = [:systems, :topics]
    tukey = select(
        filter(x -> x.test == "Tukey", thresholds),
        cell...,
        :status => :tukey_status,
    )
    other = select(
        thresholds,
        cell...,
        :test => :competitor,
        :status => :other_status,
    )

    joined = leftjoin(verdicts, tukey, on = cell, order = :left)
    joined = leftjoin(
        joined,
        other,
        on = [cell; :competitor],
        order = :left,
    )
    joined = transform(
        joined,
        [:verdict, :tukey_status, :other_status] =>
            ByRow(calibrated) => :verdict,
    )

    return select(joined, Not([:tukey_status, :other_status]))
end

"""No calibration to check, at alpha."""
function check_calibration(
    measures::DataFrame,
    thresholds::Nothing,
    rules::Rules,
)
    return nothing
end

"""The calibration's check: each procedure's FWER at its threshold in
this run, against the FWER it achieved in the run it was calibrated on,
within `margin` errors of their difference, using both runs' errors."""
function check_calibration(
    measures::DataFrame,
    thresholds::DataFrame,
    rules::Rules,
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
        [:mean_here, :fwer_there] => ((x, y) -> x .- y) => :difference,
        [:mc_error_here, :mc_error_there] =>
        ByRow((x, y) -> rules.margin * norm((x, y))) => :bound,
    )
    checked = transform(
        checked,
        [:difference, :bound] => ByRow((x, y) -> abs(x) <= y) => :passes,
    )

    return checked
end

"""The tally of the verdicts."""
function report_verdicts(verdicts::DataFrame)
    for row in eachrow(combine(groupby(verdicts, :verdict), nrow => :n))
        @info "verdict $(row.verdict): $(row.n)"
    end

    return nothing
end

"""Question 1's second part, by cell size."""
function report_near_zero(zero::DataFrame)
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

"""Nothing to report without a calibration."""
report_calibration(checked::Nothing) = nothing

"""The calibration check's tally and each failure."""
function report_calibration(checked::DataFrame)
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
    rules = Rules(
        parsed["margin"],
        parsed["power"],
        parsed["ceiling"],
        parsed["max-step"],
    )
    measures = read_table(parsed["measures"])
    comparisons = read_table(parsed["comparisons"])
    thresholds = read_table(parsed["thresholds"])
    bootstrap = read_bootstrap(parsed["bootstrap"], parsed["covariance"])

    verdicts = judge_comparisons(comparisons, bootstrap, rules)
    verdicts = calibrate(verdicts, thresholds)
    CSV.write(stdout, verdicts)

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        report_verdicts(verdicts)
        report_near_zero(near_zero(measures, rules))
        report_calibration(check_calibration(measures, thresholds, rules))
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
