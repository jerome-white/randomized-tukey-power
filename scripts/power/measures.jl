# Error rates and power of the twelve procedures from a run's records,
# and the randomized Tukey HSD's paired differences with its competitors
# (issues #39 and #40). See README.md.

using ArgParse
using CodecZlib
using CSV
using DataFrames
using JSON
using Logging
using Statistics

include("procedures.jl")

function parse_cli(args)
    s = ArgParseSettings(
        description = "Measure error rates and power from a run's records.",
    )
    @add_arg_table! s begin
        "--run"
        help = "Folder of a run with records/ and tukey/"
        required = true
        arg_type = String

        "--alpha"
        help = "Threshold at which every procedure rejects"
        required = true
        arg_type = Float64

        "--output"
        help = "Folder to write measures.csv and comparisons.csv to"
        required = true
        arg_type = String
    end

    return parse_args(args, s)
end

"""The competitors the randomized Tukey HSD is judged against (README
section 8, "Power at equal achieved error and per pair")."""
competitors() = ("HolmTTest", "HolmWilcoxon", "BHWilcoxon", "BonferroniTTest")

"""A cell size and effect step: what one record file holds."""
struct Cell
    systems::Int
    topics::Int
    step::Float64
end

"""What one record file gave: its cell; one row per simulation,
procedure, measure and distance, with the measure's value in that
simulation; and how many of the authors' recorded decisions the adjusted
p-values did not reproduce."""
struct FileMeasures
    cell::Cell
    values::DataFrame
    unreproduced::Int
end

"""The distance between a pair's systems, from its key "a,b"."""
function distance(pair::AbstractString)
    (a, b) = parse.(Float64, split(pair, ','))

    return round(Int, abs(b - a))
end

"""The lines of a gzipped JSON Lines file, parsed."""
function read_lines(path::AbstractString)
    stream = GzipDecompressorStream(open(path))
    lines = [JSON.parse(line) for line in eachline(stream)]
    close(stream)

    return lines
end

"""Call `f` with each record of a file and its line in tukey/, checking
that the two name the same simulation."""
function each_simulation(f, run::AbstractString, file::AbstractString)
    library = read_lines(joinpath(run, "tukey", file))
    stream = GzipDecompressorStream(open(joinpath(run, "records", file)))
    for (i, line) in enumerate(eachline(stream))
        record = JSON.parse(line)
        same = all(
            x -> record[x] == library[i][x],
            ("metric", "step", "run", "simulation"),
        )
        if !same
            throw(ErrorException("$file: records and tukey/ do not match"))
        end
        f(record, library[i])
    end
    close(stream)

    return nothing
end

"""One procedure's measures in one simulation, as (measure, distance,
value), distance 0 for a measure over all pairs: the FWER at step 0;
complete, any-pair and per-pair power, and per-pair power by distance,
at the other steps."""
function measured(rejected::BitVector, distances::Vector{Int}, step::Real)
    if step == 0
        return [("fwer", 0, Float64(any(rejected)))]
    end
    values = [
        ("complete", 0, Float64(all(rejected))),
        ("any", 0, Float64(any(rejected))),
        ("per_pair", 0, mean(rejected)),
    ]
    for d in sort(unique(distances))
        push!(values, ("per_pair", d, mean(rejected[distances .== d])))
    end

    return values
end

"""Whether a procedure's rejections give the authors' decision
(`computeMetric`): at step 0 whether any pair was rejected, at other
steps whether all were."""
function reproduces(rejected::BitVector, step::Real, theirs::Integer)
    decision = step == 0 ? any(rejected) : all(rejected)

    return Int(decision) == theirs
end

"""The measures of every procedure in one simulation, appended to
`rows`. Returns how many of the authors' recorded decisions are not
reproduced, which is checked where the decision was made from the same
p-values: not for the randomized Tukey HSD, whose p-values here are the
library's."""
function evaluate!(
    rows::Vector,
    record::AbstractDict,
    library::AbstractDict,
    alpha::Real,
)
    step = record["step"]
    pairs = collect(keys(record["pvalues"]["ttest"]))
    distances = distance.(pairs)
    unreproduced = 0
    for p in procedures()
        if p.base == "tukey"
            source = library["pvalues"]
        else
            source = record["pvalues"][p.base]
        end
        raw = Float64[source[y] for y in pairs]
        rejected = adjusted(p, raw) .<= alpha
        for (measure, d, value) in measured(rejected, distances, step)
            push!(
                rows,
                (
                    simulation = (record["run"], record["simulation"]),
                    test = p.name,
                    measure = measure,
                    distance = d,
                    value = value,
                ),
            )
        end

        theirs = record["authors"][p.name]
        if p.base != "tukey" && !isnothing(theirs)
            if !reproduces(rejected, step, theirs)
                unreproduced += 1
            end
        end
    end

    return unreproduced
end

"""Every procedure's measures in every simulation of one record file."""
function measure_file(run::AbstractString, file::AbstractString, alpha::Real)
    rows = NamedTuple[]
    unreproduced = 0
    cell = nothing
    each_simulation(run, file) do record, library
        if isnothing(cell)
            cell = Cell(
                length(record["scores"]),
                length(record["topics"]),
                record["step"],
            )
        end
        unreproduced += evaluate!(rows, record, library, alpha)
    end

    return FileMeasures(cell, DataFrame(rows), unreproduced)
end

"""The Monte Carlo error of a mean: the standard deviation over
simulations divided by the square root of their number."""
mc_error(x::AbstractVector) = std(x) / sqrt(length(x))

"""Cell columns before the others, and distance 0 written as missing."""
function with_cell(table::DataFrame, cell::Cell)
    table.distance = [d == 0 ? missing : d for d in table.distance]
    insertcols!(
        table,
        1,
        :systems => cell.systems,
        :topics => cell.topics,
        :step => cell.step,
    )

    return table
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
        with_cell(averaged, result.cell)
    end
    table = reduce(vcat, tables)
    sort!(table, [:systems, :topics, :step, :measure, :distance, :test])

    return table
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
            wide.difference = wide.Tukey .- wide[!, competitor]
            averaged = combine(
                groupby(wide, [:measure, :distance]),
                :Tukey => length => :n,
                :Tukey => mean => :tukey,
                competitor => mean => :other,
                :difference => mean => :difference,
                :difference => mc_error => :mc_error,
            )
            insertcols!(averaged, 1, :competitor => competitor)
        end
        with_cell(reduce(vcat, parts), result.cell)
    end
    table = reduce(vcat, tables)
    order = [:systems, :topics, :step, :measure, :distance, :competitor]
    sort!(table, order)

    return table
end

function main(run::AbstractString, alpha::Float64, output::AbstractString)
    files = record_files(run)
    results = Vector{FileMeasures}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        results[i] = measure_file(run, files[i], alpha)
    end

    mkpath(output)
    CSV.write(joinpath(output, "measures.csv"), measures_table(results))
    CSV.write(joinpath(output, "comparisons.csv"), comparisons_table(results))

    unreproduced = sum(x -> x.unreproduced, results)
    msg =
        "$(length(files)) files; $unreproduced of the authors' " *
        "decisions not reproduced at alpha $alpha"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end
    if unreproduced > 0
        exit(1)
    end

    return nothing
end

"""Every record file of a run, by its path below records/."""
function record_files(run::AbstractString)
    folder = joinpath(run, "records")
    files = String[]
    for (root, _, names) in walkdir(folder)
        for name in filter(x -> endswith(x, ".jsonl.gz"), names)
            push!(files, relpath(joinpath(root, name), folder))
        end
    end

    return sort(files)
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(parsed["run"], parsed["alpha"], parsed["output"])
end
