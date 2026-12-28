# Judge the replication claims of README section 8 on the averages over
# runs (issue #20). See README.md.

using ArgParse
using CSV
using DataFrames
using Logging

"""One check of one claim in one cell."""
Base.@kwdef struct Check
    claim::Int
    systems::Int
    topics::Int
    step::Float64
    subject::String
    value::Float64
    bound::Float64
    holds::Bool
    reversed::Bool = false
end

function parse_cli(args)
    s = ArgParseSettings(description = "Judge the replication claims.")
    @add_arg_table! s begin
        "--averages"
        help = "CSV written by average.jl"
        required = true
        arg_type = String

        "--margin"
        help = "Number of Monte Carlo errors"
        required = true
        arg_type = Float64

        "--max-step"
        help = "Largest effect step judged, the end of Figure 2"
        required = true
        arg_type = Float64

        "--power"
        help = "Power above which claims 3 and 4 apply"
        required = true
        arg_type = Float64

        "--gap"
        help = "Least gap of claim 3, at 3 systems and 50 topics"
        required = true
        arg_type = Float64
    end

    return parse_args(args, s)
end

error_at(p, n) = sqrt(p * (1 - p) / n)

"""Rates and their N, looked up by systems, topics, step and test."""
function index_rates(averages::DataFrame)
    rates = Dict{Tuple{Int,Int,Float64,String},Tuple{Float64,Int}}()
    for row in eachrow(averages)
        key = (row.systems, row.topics, row.step, row.test)
        rates[key] = (row.mean, row.n)
    end

    return rates
end

"""Claim 1: the randomized Tukey HSD's FWER is alpha within the margin."""
function claim1(rates, alpha, margin, cells)
    checks = Check[]
    for (systems, topics) in cells
        (p, n) = rates[(systems, topics, 0.0, "Tukey")]
        bound = margin * error_at(alpha, n)
        holds = abs(p - alpha) <= bound
        push!(
            checks,
            Check(;
                claim = 1,
                systems,
                topics,
                step = 0.0,
                subject = "Tukey",
                value = p - alpha,
                bound,
                holds,
            ),
        )
    end

    return checks
end

"""Claim 2: Bonferroni and Holm on the t-test below alpha at 10 topics,
ANOVA above alpha at 3 systems and 50 topics, each by the margin."""
function claim2(rates, alpha, margin, systems_run)
    checks = Check[]
    for systems in systems_run, test in ("BonferroniTTest", "HolmTTest")
        (p, n) = rates[(systems, 10, 0.0, test)]
        bound = margin * error_at(alpha, n)
        holds = alpha - p > bound
        push!(
            checks,
            Check(;
                claim = 2,
                systems,
                topics = 10,
                step = 0.0,
                subject = test,
                value = alpha - p,
                bound,
                holds,
            ),
        )
    end
    (p, n) = rates[(3, 50, 0.0, "ANOVA")]
    bound = margin * error_at(alpha, n)
    push!(
        checks,
        Check(;
            claim = 2,
            systems = 3,
            topics = 50,
            step = 0.0,
            subject = "ANOVA",
            value = p - alpha,
            bound,
            holds = p - alpha > bound,
        ),
    )

    return checks
end

"""Claim 3: the randomized Tukey HSD's power is not above that of
Wilcoxon with BH or the t-test with Bonferroni, where either exceeds the
power threshold; and its gap to the latter at 3 systems, 50 topics and
the largest step is at least the given gap."""
function claim3(rates, margin, power, gap, cells, steps)
    checks = Check[]
    for (systems, topics) in cells, step in steps
        (t, nt) = rates[(systems, topics, step, "Tukey")]
        for other in ("BHWilcoxon", "BonferroniTTest")
            (o, no) = rates[(systems, topics, step, other)]
            if max(t, o) > power
                bound = margin * hypot(error_at(t, nt), error_at(o, no))
                holds = t - o <= bound
                reversed = !holds && min(t, o) > power
                push!(
                    checks,
                    Check(;
                        claim = 3,
                        systems,
                        topics,
                        step,
                        subject = "Tukey - $other",
                        value = t - o,
                        bound,
                        holds,
                        reversed,
                    ),
                )
            end
        end
    end

    step = last(steps)
    (t, nt) = rates[(3, 50, step, "Tukey")]
    (o, no) = rates[(3, 50, step, "BonferroniTTest")]
    bound = margin * hypot(error_at(t, nt), error_at(o, no))
    push!(
        checks,
        Check(;
            claim = 3,
            systems = 3,
            topics = 50,
            step,
            subject = "gap to BonferroniTTest",
            value = o - t,
            bound,
            holds = gap - (o - t) <= bound,
        ),
    )

    return checks
end

"""Claim 4: at 5 and 10 systems the randomized Tukey HSD's power stays
below the power threshold."""
function claim4(rates, margin, power, cells, steps)
    checks = Check[]
    for (systems, topics) in cells, step in steps
        if systems in (5, 10)
            (p, n) = rates[(systems, topics, step, "Tukey")]
            bound = margin * error_at(power, n)
            push!(
                checks,
                Check(;
                    claim = 4,
                    systems,
                    topics,
                    step,
                    subject = "Tukey",
                    value = p - power,
                    bound,
                    holds = p - power <= bound,
                ),
            )
        end
    end

    return checks
end

"""Claim 5: at 3 systems and the largest step, the randomized Tukey
HSD's power is higher at 50 topics than at 10."""
function claim5(rates, margin, steps)
    step = last(steps)
    (p10, n10) = rates[(3, 10, step, "Tukey")]
    (p50, n50) = rates[(3, 50, step, "Tukey")]
    bound = margin * hypot(error_at(p10, n10), error_at(p50, n50))

    return [
        Check(;
            claim = 5,
            systems = 3,
            topics = 50,
            step,
            subject = "Tukey at 10 topics - at 50",
            value = p10 - p50,
            bound,
            holds = p10 - p50 <= bound,
        ),
    ]
end

"""The verdict of README section 8 from the checks."""
function verdict(checks::Vector{Check})
    failed = filter(x -> !x.holds, checks)
    if any(x -> x.claim == 1, failed) || any(x -> x.reversed, failed)
        return "not replicated"
    elseif !isempty(failed)
        return "partly replicated"
    else
        return "replicated"
    end
end

function write_csv_stdout(checks::Vector{Check})
    buf = IOBuffer()
    CSV.write(buf, checks)
    print(stdout, String(take!(buf)))

    return nothing
end

function main(
    path::AbstractString,
    margin::Float64,
    max_step::Float64,
    power::Float64,
    gap::Float64,
)
    averages = DataFrame(CSV.File(path))
    alpha = only(unique(averages.alpha))
    rates = index_rates(averages)

    cells = sort(unique(zip(averages.systems, averages.topics)))
    systems_run = sort(unique(averages.systems))
    steps = sort(filter(x -> 0 < x <= max_step + 1e-9, unique(averages.step)))
    if !isapprox(last(steps), max_step)
        throw(ErrorException("no step at $max_step in $path"))
    end

    checks = vcat(
        claim1(rates, alpha, margin, cells),
        claim2(rates, alpha, margin, systems_run),
        claim3(rates, margin, power, gap, cells, steps),
        claim4(rates, margin, power, cells, steps),
        claim5(rates, margin, steps),
    )
    write_csv_stdout(checks)

    failed = count(x -> !x.holds, checks)
    msg =
        "$(length(checks)) checks on $(length(cells)) cell sizes and " *
        "$(length(steps)) steps, $failed failed: $(verdict(checks))"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(
        parsed["averages"],
        parsed["margin"],
        parsed["max-step"],
        parsed["power"],
        parsed["gap"],
    )
end
