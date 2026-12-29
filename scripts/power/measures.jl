# Error rates and power of the twelve procedures from a run's records,
# and the randomized Tukey HSD's paired differences with its competitors
# (issues #39 and #40). See README.md.

using ArgParse
using CodecZlib
using CSV
using DataFrames
using JSON
using Logging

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

"""Count, sum and sum of squares of a quantity over simulations."""
mutable struct Moments
    n::Int
    sum::Float64
    squares::Float64
end

Moments() = Moments(0, 0.0, 0.0)

function add!(moments::Moments, x::Real)
    moments.n += 1
    moments.sum += x
    moments.squares += x^2

    return moments
end

mean(moments::Moments) = moments.sum / moments.n

"""The Monte Carlo error of the mean: the standard deviation over
simulations divided by sqrt(n)."""
function mc_error(moments::Moments)
    m = mean(moments)
    variance = (moments.squares - moments.n * m^2) / (moments.n - 1)

    return sqrt(max(variance, 0.0) / moments.n)
end

"""What a procedure did in one simulation: each measure's value, keyed by
(measure, distance), distance 0 for a measure over all pairs."""
function measured(rejected::BitVector, distances::Vector{Int}, step)
    values = Dict{Tuple{String,Int},Float64}()
    if step == 0
        values[("fwer", 0)] = any(rejected)
    else
        values[("complete", 0)] = all(rejected)
        values[("any", 0)] = any(rejected)
        values[("per_pair", 0)] = sum(rejected) / length(rejected)
        for d in sort(unique(distances))
            at = distances .== d
            values[("per_pair", d)] = sum(rejected[at]) / count(at)
        end
    end

    return values
end

"""The distance between a pair's systems, from its key "a,b"."""
function distance(pair::AbstractString)
    (a, b) = parse.(Float64, split(pair, ','))

    return round(Int, abs(b - a))
end

"""Lines of a gzipped JSON Lines file, parsed, one at a time."""
function each_record(f, path)
    stream = GzipDecompressorStream(open(path))
    for line in eachline(stream)
        f(JSON.parse(line))
    end
    close(stream)

    return nothing
end

"""One record file and its tukey/ counterpart: one cell size and step.
Returns the cell, the moments of each procedure's measures, those of the
randomized Tukey HSD's differences with each competitor, and how many of
the authors' recorded decisions the adjusted p-values at alpha do not
reproduce."""
function measure_file(run, file, alpha)
    library = Any[]
    each_record(x -> push!(library, x), joinpath(run, "tukey", file))

    cell = nothing
    measures = Dict{Tuple{String,String,Int},Moments}()
    differences = Dict{Tuple{String,String,Int},Moments}()
    unreproduced = 0
    line = 0
    each_record(joinpath(run, "records", file)) do record
        line += 1
        ours = library[line]
        same = all(
            x -> record[x] == ours[x],
            ("metric", "step", "run", "simulation"),
        )
        if !same
            throw(ErrorException("$file: records and tukey/ do not match"))
        end
        step = record["step"]
        if isnothing(cell)
            cell = (
                systems = length(record["scores"]),
                topics = length(record["topics"]),
                step = step,
            )
        end

        pairs = collect(keys(record["pvalues"]["ttest"]))
        distances = distance.(pairs)
        values = Dict{String,Dict{Tuple{String,Int},Float64}}()
        for x in procedures()
            if x.base == "tukey"
                source = ours["pvalues"]
            else
                source = record["pvalues"][x.base]
            end
            raw = Float64[source[y] for y in pairs]
            rejected = adjusted(x.correction, raw) .<= alpha
            values[x.name] = measured(rejected, distances, step)

            # The authors' decision is checked where it was made from the
            # same p-values: not for the randomized Tukey HSD, whose
            # p-values here are the library's.
            theirs = record["authors"][x.name]
            if x.base != "tukey" && !isnothing(theirs)
                n = sum(rejected)
                decision = step == 0 ? n > 0 : n == length(rejected)
                if Int(decision) != theirs
                    unreproduced += 1
                end
            end
        end

        for (name, measured_values) in values
            for ((measure, d), v) in measured_values
                key = (name, measure, d)
                add!(get!(Moments, measures, key), v)
            end
        end
        for competitor in competitors()
            for ((measure, d), v) in values["Tukey"]
                key = (competitor, measure, d)
                difference = v - values[competitor][(measure, d)]
                add!(get!(Moments, differences, key), difference)
            end
        end
    end

    return (cell, measures, differences, unreproduced)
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

distance_or_missing(d) = d == 0 ? missing : d

function tables(results)
    measures = DataFrame()
    comparisons = DataFrame()
    for (cell, moments, differences, _) in results
        for ((test, measure, d), x) in moments
            push!(
                measures,
                (
                    systems = cell.systems,
                    topics = cell.topics,
                    step = cell.step,
                    test = test,
                    measure = measure,
                    distance = distance_or_missing(d),
                    n = x.n,
                    mean = mean(x),
                    mc_error = mc_error(x),
                );
                promote = true,
            )
        end
        for ((competitor, measure, d), x) in differences
            tukey = moments[("Tukey", measure, d)]
            other = moments[(competitor, measure, d)]
            push!(
                comparisons,
                (
                    systems = cell.systems,
                    topics = cell.topics,
                    step = cell.step,
                    competitor = competitor,
                    measure = measure,
                    distance = distance_or_missing(d),
                    n = x.n,
                    tukey = mean(tukey),
                    other = mean(other),
                    difference = mean(x),
                    mc_error = mc_error(x),
                );
                promote = true,
            )
        end
    end
    order = [:systems, :topics, :step, :measure, :distance]
    sort!(measures, vcat(order, :test))
    sort!(comparisons, vcat(order, :competitor))

    return (measures, comparisons)
end

function main(run::AbstractString, alpha::Float64, output::AbstractString)
    files = record_files(run)
    results = Vector{Any}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        results[i] = measure_file(run, files[i], alpha)
    end

    (measures, comparisons) = tables(results)
    mkpath(output)
    CSV.write(joinpath(output, "measures.csv"), measures)
    CSV.write(joinpath(output, "comparisons.csv"), comparisons)

    unreproduced = sum(x -> x[4], results)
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

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(parsed["run"], parsed["alpha"], parsed["output"])
end
