# Average the per-run output of one reduced run over the runs (issue #20).
# See README.md.

using ArgParse
using CSV
using Logging

"""One cell size and effect step: the files that are averaged together."""
Base.@kwdef struct Cell
    metric::String
    alpha::Float64
    systems::Int
    topics::Int
    simulations::Int
    step::Float64
end

"""Running sums of one cell's per-run rates, one sum per test."""
mutable struct Sums
    tests::Vector{String}
    sums::Vector{Float64}
    runs::Int
end

"""One line of the output: the average rate of one test in one cell."""
Base.@kwdef struct AverageRow
    metric::String
    alpha::Float64
    systems::Int
    topics::Int
    step::Float64
    test::String
    runs::Int
    simulations::Int
    n::Int
    mean::Float64
    mc_error::Float64
end

function parse_cli(args)
    s = ArgParseSettings(description = "Average a reduced run over its runs.")
    @add_arg_table! s begin
        "--run"
        help = "Folder of one run of scripts/reduced/run.sh"
        required = true
        arg_type = String

        "--chunks-per-thread"
        help = "Work chunks per thread, to balance the load"
        arg_type = Int
        default = 4
    end

    return parse_args(args, s)
end

"""Every per-run file of the run, with the cell it belongs to."""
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
    run_file = r"^.+-es-(?<step>[0-9.]+)\.tsv$"

    files = Tuple{Cell,String}[]
    for folder in readdir(run)
        m = match(cell_folder, folder)
        isnothing(m) && continue
        for name in readdir(joinpath(run, folder))
            f = match(run_file, name)
            if isnothing(f)
                throw(ErrorException("unexpected file $folder/$name"))
            end
            cell = Cell(;
                metric = m[:metric],
                alpha = parse(Float64, m[:alpha]),
                systems = parse(Int, m[:systems]),
                topics = parse(Int, m[:topics]),
                simulations = parse(Int, m[:simulations]),
                step = parse(Float64, f[:step]),
            )
            push!(files, (cell, joinpath(run, folder, name)))
        end
    end
    isempty(files) && throw(ErrorException("no per-run files in $run"))

    return files
end

"""The tests and rates of one per-run file: a header and one line."""
function read_rates(path::AbstractString)
    lines = readlines(path)
    if length(lines) != 2
        throw(ErrorException("$path has $(length(lines)) lines, not 2"))
    end
    tests = split(lines[1], '\t')
    rates = parse.(Float64, split(lines[2], '\t'))
    if length(tests) != length(rates)
        msg = "$path has $(length(tests)) tests and $(length(rates)) rates"
        throw(ErrorException(msg))
    end

    return String.(tests), rates
end

function add!(sums::Dict{Cell,Sums}, cell::Cell, tests, rates, path)
    acc = get!(() -> Sums(tests, zeros(length(rates)), 0), sums, cell)
    if acc.tests != tests
        throw(ErrorException("$path lists other tests than its cell"))
    end
    acc.sums .+= rates
    acc.runs += 1

    return nothing
end

function merge_sums!(into::Dict{Cell,Sums}, from::Dict{Cell,Sums})
    for (cell, acc) in from
        if haskey(into, cell)
            total = into[cell]
            if total.tests != acc.tests
                throw(ErrorException("cell $cell lists different tests"))
            end
            total.sums .+= acc.sums
            total.runs += acc.runs
        else
            into[cell] = acc
        end
    end

    return into
end

"""Sum the rates of every cell, reading the files on all threads."""
function sum_rates(files::Vector{Tuple{Cell,String}}, chunks_per_thread::Int)
    nchunks = max(1, Threads.nthreads() * chunks_per_thread)
    chunks = Iterators.partition(files, cld(length(files), nchunks))
    tasks = map(chunks) do chunk
        Threads.@spawn begin
            local_sums = Dict{Cell,Sums}()
            for (cell, path) in chunk
                tests, rates = read_rates(path)
                add!(local_sums, cell, tests, rates, path)
            end
            local_sums
        end
    end

    return foldl(merge_sums!, fetch.(tasks); init = Dict{Cell,Sums}())
end

"""Check that every cell averages the same number of runs, and return it."""
function check_runs(sums::Dict{Cell,Sums})
    counts = unique(acc.runs for acc in values(sums))
    if length(counts) != 1
        msg = "cells average different numbers of runs: $counts"
        throw(ErrorException(msg))
    end

    return only(counts)
end

function average_rows(sums::Dict{Cell,Sums})
    rows = AverageRow[]
    key(c) = (c.metric, c.alpha, c.systems, c.topics, c.step)
    order = sort(collect(keys(sums)); by = key)
    for cell in order
        acc = sums[cell]
        n = acc.runs * cell.simulations
        for (test, total) in zip(acc.tests, acc.sums)
            mean = total / acc.runs
            push!(
                rows,
                AverageRow(;
                    metric = cell.metric,
                    alpha = cell.alpha,
                    systems = cell.systems,
                    topics = cell.topics,
                    step = cell.step,
                    test,
                    runs = acc.runs,
                    simulations = cell.simulations,
                    n,
                    mean,
                    mc_error = sqrt(mean * (1 - mean) / n),
                ),
            )
        end
    end

    return rows
end

function write_csv_stdout(rows::Vector{AverageRow})
    buf = IOBuffer()
    CSV.write(buf, rows)
    print(stdout, String(take!(buf)))

    return nothing
end

function main(run::AbstractString, chunks_per_thread::Int)
    files = list_files(run)
    sums = sum_rates(files, chunks_per_thread)
    runs = check_runs(sums)
    write_csv_stdout(average_rows(sums))

    msg =
        "$(length(files)) files, $(length(sums)) cells of $runs runs, " *
        "$(Threads.nthreads()) threads"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(parsed["run"], parsed["chunks-per-thread"])
end
