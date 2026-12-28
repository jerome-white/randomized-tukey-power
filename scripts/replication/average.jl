# Average the per-run output of one reduced run over the runs (issue #20).
# See README.md.

using ArgParse
using CSV
using DataFrames
using Logging

"""One per-run file and its place in the grid."""
Base.@kwdef struct RunFile
    metric::String
    alpha::Float64
    systems::Int
    topics::Int
    simulations::Int
    step::Float64
    run::String
    path::String
end

function parse_cli(args)
    s = ArgParseSettings(description = "Average a reduced run over its runs.")
    @add_arg_table! s begin
        "--run"
        help = "Folder of one run of scripts/reduced/run.sh"
        required = true
        arg_type = String
    end

    return parse_args(args, s)
end

"""Every per-run file of the run, with its place in the grid."""
function list_files(run::AbstractString)
    # The names the authors' code gives its folders and files.
    cell_folder = Regex(
        "^logreg_[^_]+" *
        "_alpha-(?<alpha>[0-9.]+)" *
        "_(?<metric>[^_]+)" *
        "_systems-(?<systems>\\d+)" *
        "_topics-(?<topics>\\d+)" *
        "_sims_(?<simulations>\\d+)\$",
    )
    run_file = r"^(?<run>.+)-es-(?<step>[0-9.]+)\.tsv$"

    files = RunFile[]
    for folder in readdir(run)
        m = match(cell_folder, folder)
        if !isnothing(m)
            for name in readdir(joinpath(run, folder))
                f = match(run_file, name)
                if isnothing(f)
                    throw(ErrorException("unexpected file $folder/$name"))
                end
                push!(
                    files,
                    RunFile(;
                        metric = m[:metric],
                        alpha = parse(Float64, m[:alpha]),
                        systems = parse(Int, m[:systems]),
                        topics = parse(Int, m[:topics]),
                        simulations = parse(Int, m[:simulations]),
                        step = parse(Float64, f[:step]),
                        run = f[:run],
                        path = joinpath(run, folder, name),
                    ),
                )
            end
        end
    end

    if isempty(files)
        throw(ErrorException("no per-run files in $run"))
    end

    return files
end

"""The tests and rates of one per-run file: a header and one line."""
function read_rates(path::AbstractString)
    lines = readlines(path)
    if length(lines) != 2
        throw(ErrorException("$path has $(length(lines)) lines, not 2"))
    end
    tests = String.(split(lines[1], '\t'))
    rates = parse.(Float64, split(lines[2], '\t'))
    if length(tests) != length(rates)
        msg = "$path has $(length(tests)) tests and $(length(rates)) rates"
        throw(ErrorException(msg))
    end

    return tests, rates
end

"""One row per file and test; the files are read on all threads."""
function read_all(files::Vector{RunFile})
    rates = Vector{Tuple{Vector{String},Vector{Float64}}}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        rates[i] = read_rates(files[i].path)
    end

    rows = DataFrame(
        metric = String[],
        alpha = Float64[],
        systems = Int[],
        topics = Int[],
        simulations = Int[],
        step = Float64[],
        run = String[],
        test = String[],
        rate = Float64[],
    )
    for (file, (tests, values)) in zip(files, rates)
        for (test, rate) in zip(tests, values)
            push!(
                rows,
                (
                    file.metric,
                    file.alpha,
                    file.systems,
                    file.topics,
                    file.simulations,
                    file.step,
                    file.run,
                    test,
                    rate,
                ),
            )
        end
    end

    return rows
end

"""The average of each test over the runs, in every cell and step."""
function average(rows::DataFrame)
    by = [:metric, :alpha, :systems, :topics, :step, :test]
    averages = combine(
        groupby(rows, by),
        :run => length => :runs,
        :simulations => (s -> only(unique(s))) => :simulations,
        :rate => (r -> sum(r) / length(r)) => :mean,
    )

    counts = unique(averages.runs)
    if length(counts) != 1
        msg = "cells average different numbers of runs: $counts"
        throw(ErrorException(msg))
    end

    averages.n = averages.runs .* averages.simulations
    p = averages.mean
    averages.mc_error = sqrt.(p .* (1 .- p) ./ averages.n)
    sort!(averages, by)

    return averages
end

function write_csv_stdout(averages::DataFrame)
    buf = IOBuffer()
    CSV.write(buf, averages)
    print(stdout, String(take!(buf)))

    return nothing
end

function main(run::AbstractString)
    files = list_files(run)
    averages = average(read_all(files))
    write_csv_stdout(averages)

    msg =
        "$(length(files)) files, $(only(unique(averages.runs))) runs per " *
        "cell, $(Threads.nthreads()) threads"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(parsed["run"])
end
