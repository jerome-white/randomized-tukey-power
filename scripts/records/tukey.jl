# Compute the randomized Tukey HSD's p-values from a run's simulation
# records with RandomizedTukeyHSD.jl (issue #56). See README.md.

using ArgParse
using CodecZlib
using Dates
using JSON
using Logging
using Printf
using Random
using RandomizedTukeyHSD
using SHA

function parse_cli(args)
    s = ArgParseSettings(
        description = "Compute the randomized Tukey HSD from records.",
    )
    @add_arg_table! s begin
        "--run"
        help = "Folder of one run of scripts/reduced/run.sh, made with -R"
        required = true
        arg_type = String

        "--trials"
        help = "Permutations per simulation"
        required = true
        arg_type = Int

        "--seed"
        help = "Base seed, from which each simulation's seed is derived"
        required = true
        arg_type = UInt64
    end

    return parse_args(args, s)
end

"""A simulation's seed: the first 8 bytes of the SHA-256 of the base seed
and the fields that name the simulation, so it does not depend on the
Julia version or on the order the simulations are taken in."""
function seed_for(base::UInt64, record)
    name = @sprintf(
        "%d|%s|%.2f|%.3f|%s|%d",
        base,
        record["metric"],
        record["alpha"],
        record["step"],
        record["run"],
        record["simulation"],
    )
    digest = sha256(name)
    interpretation = reinterpret(UInt64, digest[1:8])

    return interpretation[1]
end

"""The randomized Tukey HSD's p-value for each pair of a record's
systems, keyed as the record keys its pairs ("a,b", a before b in the
order of the record's scores)."""
function pvalues_for(record, trials::Int, base::UInt64)
    systems = collect(keys(record["scores"]))
    topics = length(record["topics"])
    responses = Matrix{Float64}(undef, topics, length(systems))
    for (i, system) in enumerate(systems)
        responses[:, i] = Float64.(record["scores"][system])
    end
    problem = RandomizedTukeyProblem(responses; treatments = systems)
    rng = Xoshiro(seed_for(base, record))
    results = solve(problem, FixedTrials(trials); rng = rng)

    position = Dict(y => x for (x, y) in enumerate(systems))
    pvalues = JSON.Object{String,Any}()
    for row in results
        (a, b) = (string(row.treatment1), string(row.treatment2))
        if position[a] > position[b]
            (a, b) = (b, a)
        end
        pvalues["$a,$b"] = row.pvalue
    end

    return pvalues
end

"""Every record file of a run, by its path below records/."""
function record_files(run::AbstractString)
    folder = joinpath(run, "records")
    if !isdir(folder)
        throw(ErrorException("no records in $run (made without -R?)"))
    end
    files = String[]
    for (root, _, names) in walkdir(folder)
        for name in names
            if endswith(name, ".jsonl.gz")
                push!(files, relpath(joinpath(root, name), folder))
            end
        end
    end

    return sort(files)
end

"""Write the p-values of every record in one file to its counterpart
under tukey/, which must not exist. Returns the number of lines."""
function compute_file(run, file, trials, base)
    source = joinpath(run, "records", file)
    target = joinpath(run, "tukey", file)
    if ispath(target)
        throw(ErrorException("$target exists"))
    end
    mkpath(dirname(target))

    lines = 0
    input = GzipDecompressorStream(open(source))
    output = GzipCompressorStream(open(target, "w"))
    for line in eachline(input)
        record = JSON.parse(line)
        result = (
            metric = record["metric"],
            alpha = record["alpha"],
            step = record["step"],
            run = record["run"],
            simulation = record["simulation"],
            pvalues = pvalues_for(record, trials, base),
        )
        println(output, JSON.json(result))
        lines += 1
    end
    close(output)
    close(input)

    return lines
end

function main(run::AbstractString, trials::Int, base::UInt64)
    start = now(UTC)
    lines = 0
    files = record_files(run)
    for file in files
        lines += compute_file(run, file, trials, base)
    end

    summary = (
        start = string(start, "Z"),
        finish = string(now(UTC), "Z"),
        commit = readchomp(`git describe --always --dirty --abbrev=40`),
        library = string(pkgversion(RandomizedTukeyHSD)),
        trials = trials,
        seed = string(base),
        threads = Threads.nthreads(),
        files = length(files),
        simulations = lines,
    )
    open(joinpath(run, "tukey.json"), "w") do io
        println(io, JSON.json(summary))
    end

    msg = "$lines simulations in $(length(files)) files, $trials trials each"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(parsed["run"], parsed["trials"], parsed["seed"])
end
