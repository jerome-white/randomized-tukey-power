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

"""One row per file and test.

CSV.jl reads the files in parallel, one task per file, on all of Julia's
threads, and labels each row with the index of its file.
"""
function read_all(files::Vector{RunFile})
    rates = DataFrame(
        CSV.File(
            [file.path for file in files];
            delim = '\t',
            types = Float64,
            strict = true,
            source = :file => eachindex(files),
        ),
    )

    rows_per_file = zeros(Int, length(files))
    for i in rates.file
        rows_per_file[i] += 1
    end
    short = findfirst(!=(1), rows_per_file)
    if !isnothing(short)
        msg = "$(files[short].path) is not a header and one line of rates"
        throw(ErrorException(msg))
    end

    # A test missing from a file leaves that file's cell empty. The test
    # missing from the fewest files names a file that lists other tests.
    gaps = [count(ismissing, col) for col in eachcol(rates)]
    if any(>(0), gaps)
        i = argmin(x -> gaps[x] > 0 ? gaps[x] : typemax(Int), eachindex(gaps))
        row = findfirst(ismissing, rates[!, i])
        path = files[rates.file[row]].path
        test = names(rates)[i]
        throw(ErrorException(
            "$path lists other tests than the rest: no $test",
        ))
    end

    cols = [x => [getfield(y, x) for y in files] for x in fieldnames(RunFile)]
    push!(cols, :file => collect(eachindex(files)))
    grid = DataFrame(cols)

    long = stack(rates, Not(:file); variable_name = :test, value_name = :rate)
    rows = innerjoin(grid, long; on = :file)

    return select(rows, Not([:file, :path]))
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

    return transform(
        averages,
        [:runs, :simulations] => ((r, s) -> r .* s) => :n,
        [:mean, :runs, :simulations] =>
            ((m, r, s) -> sqrt.(m .* (1 .- m) ./ (r .* s))) => :mc_error,
    )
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
        "$(length(files)) files, " *
        "$(only(unique(averages.runs))) runs per cell, " *
        "$(Threads.nthreads()) threads"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(parsed["run"])
end
