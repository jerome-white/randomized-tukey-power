# Error rates and power of the twelve procedures from a run's records,
# and the randomized Tukey HSD's paired differences with its competitors
# (issues #39 and #40). See README.md.

using ArgParse
using CSV
using DataFrames
using Logging
using Statistics

include("Power.jl")
using .Power

function parse_cli(args)
    s = ArgParseSettings(
        description = "Measure error rates and power from a run's records.",
    )
    @add_arg_table! s begin
        "--run"
        help = "Folder of a run with records/ and tukey/"
        required = true
        arg_type = String

        "--output"
        help = "Folder to write measures.csv and comparisons.csv to"
        required = true
        arg_type = String
    end

    add_arg_group!(s, "threshold", exclusive = true, required = true)
    @add_arg_table! s begin
        "--alpha"
        help = "Threshold at which every procedure rejects"
        arg_type = Float64

        "--thresholds"
        help = "thresholds.csv from thresholds.jl: each procedure's own"
        arg_type = String
    end

    return parse_args(args, s)
end

"""What one record file gave: its cell size and step; one row per
simulation, procedure, measure and distance, with the measure's value in
that simulation; and how many of the authors' recorded decisions the
adjusted p-values did not reproduce, or nothing where they were not
checked."""
struct FileMeasures
    cell::Cell
    step::Float64
    values::DataFrame
    unreproduced::Union{Int,Nothing}
end

"""The measures at a step over all pairs: the FWER at step 0, where
every null hypothesis is true; complete, any-pair and per-pair power
above it."""
function measures_at(step::Real)
    if step == 0
        return ("fwer",)
    end

    return ("complete", "any", "per_pair")
end

"""One procedure's measures in a file's simulations, a row per
simulation and measure: over all pairs (distance 0) and, for per-pair
power, over the pairs at each distance."""
function procedure_values(
    s::Simulations,
    test::AbstractString,
    t::Thresholds,
)
    r = rejected(s, test, t)
    n = size(r, 2)
    parts = DataFrame[]
    for measure in measures_at(s.step)
        value = per_simulation(r, measure)
        part = DataFrame(
            simulation = 1:n,
            measure = measure,
            distance = 0,
            value = value,
        )
        push!(parts, part)
    end
    if s.step > 0
        for d in unique(s.distances)
            value = per_simulation(r[s.distances .== d, :], "per_pair")
            part = DataFrame(
                simulation = 1:n,
                measure = "per_pair",
                distance = d,
                value = value,
            )
            push!(parts, part)
        end
    end

    return insertcols(reduce(vcat, parts), 2, :test => test)
end

"""How many of the authors' recorded decisions (`computeMetric`: at step
0 whether any pair was rejected, at other steps whether all were) the
adjusted p-values do not reproduce at alpha. Checked where the decision
was made from the same p-values: not for the randomized Tukey HSD, whose
p-values here are the library's."""
function unreproduced(s::Simulations, t::Alpha)
    decision = s.step == 0 ? "fwer" : "complete"
    n = 0
    for p in filter(x -> x.base != "tukey", procedures())
        ours = per_simulation(rejected(s, p.name, t), decision)
        for (x, y) in zip(ours, s.authors[p.name])
            if !isnothing(y) && Int(x) != y
                n += 1
            end
        end
    end

    return n
end

"""Not checked at calibrated thresholds: the authors decided at alpha."""
unreproduced(s::Simulations, t::Calibrated) = nothing

"""Every procedure's measures in every simulation of one record file."""
function measure(s::Simulations, t::Thresholds)
    parts = map(x -> procedure_values(s, x.name, t), procedures())
    values = reduce(vcat, parts)

    return FileMeasures(s.cell, s.step, values, unreproduced(s, t))
end

"""The Monte Carlo error of a mean: the standard deviation over
simulations divided by the square root of their number."""
mc_error(x::AbstractVector) = std(x) / sqrt(length(x))

"""Cell columns before the others, and distance 0 written as missing."""
function with_cell(table::DataFrame, result::FileMeasures)
    table = transform(
        table,
        :distance => ByRow(x -> x == 0 ? missing : x) => :distance,
    )

    return insertcols(
        table,
        1,
        pairs(columns(result.cell))...,
        :step => result.step,
    )
end

"""Each procedure's measures, averaged over simulations, per cell."""
function measures_table(results::Vector{FileMeasures})
    tables = map(results) do result
        averaged = combine(
            groupby(result.values, [:test, :measure, :distance]),
            :value => length => :n,
            :value => mean => :mean,
            :value => mc_error => :mc_error,
        )
        with_cell(averaged, result)
    end
    return reduce(vcat, tables)
end

"""The randomized Tukey HSD's paired difference with each competitor,
averaged over simulations, per cell."""
function comparisons_table(results::Vector{FileMeasures})
    tables = map(results) do result
        wide = unstack(
            result.values,
            [:simulation, :measure, :distance],
            :test,
            :value,
        )
        parts = map(competitors()) do competitor
            paired = transform(
                wide,
                ["Tukey", competitor] => ((x, y) -> x .- y) => :difference,
            )
            averaged = combine(
                groupby(paired, [:measure, :distance]),
                :Tukey => length => :n,
                :Tukey => mean => :tukey,
                competitor => mean => :other,
                :difference => mean => :difference,
                :difference => mc_error => :mc_error,
            )
            insertcols(averaged, 1, :competitor => competitor)
        end
        with_cell(reduce(vcat, parts), result)
    end
    return reduce(vcat, tables)
end

"""The report on the authors' decisions at alpha, and whether any was
not reproduced."""
function check(results::Vector{FileMeasures}, t::Alpha)
    n = sum(x -> x.unreproduced, results)
    message =
        "$(length(results)) files; $n of the authors' decisions not " *
        "reproduced at alpha $(t.level)"

    return (message, n > 0)
end

"""The report at calibrated thresholds, where nothing is checked."""
function check(results::Vector{FileMeasures}, t::Calibrated)
    message =
        "$(length(results)) files at the calibrated thresholds; the " *
        "authors' decisions are checked at alpha only"

    return (message, false)
end

function main(parsed::AbstractDict)
    (run, output) = (parsed["run"], parsed["output"])
    t = thresholds(parsed["alpha"], parsed["thresholds"])

    files = record_files(run)
    results = Vector{FileMeasures}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        results[i] = measure(load(Simulations, run, files[i]), t)
    end

    mkpath(output)
    CSV.write(joinpath(output, "measures.csv"), measures_table(results))
    CSV.write(joinpath(output, "comparisons.csv"), comparisons_table(results))

    (message, failed) = check(results, t)
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info message
    end
    if failed
        exit(1)
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    main(parse_cli(ARGS))
end
