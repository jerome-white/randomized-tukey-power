# Answer the questions of issue #29 on the effect steps past those the
# paper plots. See README.md.

using ArgParse
using CSV
using DataFrames
using Logging

"""One finding: a check of one question in one cell."""
Base.@kwdef struct Finding
    question::Int
    systems::Int
    topics::Int
    step::Float64
    subject::String
    value::Float64
    bound::Float64
    holds::Bool
end

function parse_cli(args)
    s = ArgParseSettings(description = "Check the trends past Figure 2.")
    @add_arg_table! s begin
        "--averages"
        help = "CSV written by average.jl"
        required = true
        arg_type = String

        "--margin"
        help = "Number of Monte Carlo errors"
        required = true
        arg_type = Float64

        "--min-step"
        help = "Smallest effect step checked"
        required = true
        arg_type = Float64

        "--power"
        help = "Power above which questions 1 and 2 apply"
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

"""Question 1: claim 3's ordering, where either power exceeds the
threshold."""
function question1(rates, margin, power, cells, steps)
    findings = Finding[]
    for (systems, topics) in cells, step in steps
        (t, nt) = rates[(systems, topics, step, "Tukey")]
        for other in ("BHWilcoxon", "BonferroniTTest")
            (o, no) = rates[(systems, topics, step, other)]
            if max(t, o) > power
                bound = margin * hypot(error_at(t, nt), error_at(o, no))
                push!(
                    findings,
                    Finding(;
                        question = 1,
                        systems,
                        topics,
                        step,
                        subject = "Tukey - $other",
                        value = t - o,
                        bound,
                        holds = t - o <= bound,
                    ),
                )
            end
        end
    end

    return findings
end

"""Question 2: claim 4, the randomized Tukey HSD's power at 5 and 10
systems staying below the threshold."""
function question2(rates, margin, power, cells, steps)
    findings = Finding[]
    for (systems, topics) in cells, step in steps
        if systems in (5, 10)
            (p, n) = rates[(systems, topics, step, "Tukey")]
            bound = margin * error_at(power, n)
            push!(
                findings,
                Finding(;
                    question = 2,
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

    return findings
end

"""Question 3: each test's power does not fall from one step to the
next by more than the margin. `step` is the later of the two."""
function question3(rates, margin, cells, steps, tests)
    findings = Finding[]
    for (systems, topics) in cells, test in tests
        for (before, after) in zip(steps[1:end-1], steps[2:end])
            (p1, n1) = rates[(systems, topics, before, test)]
            (p2, n2) = rates[(systems, topics, after, test)]
            bound = margin * hypot(error_at(p1, n1), error_at(p2, n2))
            push!(
                findings,
                Finding(;
                    question = 3,
                    systems,
                    topics,
                    step = after,
                    subject = test,
                    value = p1 - p2,
                    bound,
                    holds = p1 - p2 <= bound,
                ),
            )
        end
    end

    return findings
end

function write_csv_stdout(findings::Vector{Finding})
    buf = IOBuffer()
    CSV.write(buf, findings)
    print(stdout, String(take!(buf)))

    return nothing
end

function main(
    path::AbstractString,
    margin::Float64,
    min_step::Float64,
    power::Float64,
)
    averages = DataFrame(CSV.File(path))
    rates = index_rates(averages)

    cells = sort(unique(zip(averages.systems, averages.topics)))
    tests = sort(unique(averages.test))
    steps = sort(filter(x -> x >= min_step - 1e-9, unique(averages.step)))

    findings = vcat(
        question1(rates, margin, power, cells, steps),
        question2(rates, margin, power, cells, steps),
        question3(rates, margin, cells, steps, tests),
    )
    write_csv_stdout(findings)

    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        for question in 1:3
            asked = filter(x -> x.question == question, findings)
            failed = count(x -> !x.holds, asked)
            @info "question $question: $(length(asked)) checks, $failed failed"
        end
        @info "steps $(first(steps)) to $(last(steps)), $(length(steps)) steps"
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(
        parsed["averages"],
        parsed["margin"],
        parsed["min-step"],
        parsed["power"],
    )
end
