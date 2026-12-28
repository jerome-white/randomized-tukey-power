# Compare the library's randomized Tukey HSD p-values (tukey.jl) with the
# authors' Java ones in the same records (issue #56). See README.md.

using ArgParse
using CodecZlib
using JSON
using Logging

function parse_cli(args)
    s = ArgParseSettings(
        description = "Compare the library's and the authors' p-values.",
    )
    @add_arg_table! s begin
        "--run"
        help = "Folder of a run with records/ and tukey/"
        required = true
        arg_type = String

        "--trials"
        help = "Permutations behind each p-value, in both"
        required = true
        arg_type = Int

        "--margin"
        help = "Monte Carlo errors within which two p-values agree"
        required = true
        arg_type = Float64
    end

    return parse_args(args, s)
end

"""Lines of a gzipped JSON Lines file, parsed."""
function read_lines(path)
    stream = GzipDecompressorStream(open(path))
    lines = [JSON.parse(x) for x in eachline(stream)]
    close(stream)

    return lines
end

"""How far apart two p-values from B permutations each are, in standard
errors of their difference, sqrt(2 p (1 - p) / B) at their mean p; 0
when both are equal."""
function distance(p1, p2, trials)
    if p1 == p2
        return 0.0
    end
    p = (p1 + p2) / 2

    return abs(p1 - p2) / sqrt(2 * p * (1 - p) / trials)
end

function main(run::AbstractString, trials::Int, margin::Float64)
    compared = 0
    outside = 0
    largest = 0.0
    folder = joinpath(run, "records")
    for (root, _, names) in walkdir(folder)
        for name in filter(x -> endswith(x, ".jsonl.gz"), names)
            file = relpath(joinpath(root, name), folder)
            records = read_lines(joinpath(run, "records", file))
            library = read_lines(joinpath(run, "tukey", file))
            if length(records) != length(library)
                throw(ErrorException("$file: line counts differ"))
            end
            for (record, ours) in zip(records, library)
                same = all(
                    x -> record[x] == ours[x],
                    ("metric", "step", "run", "simulation"),
                )
                if !same
                    throw(ErrorException("$file: lines do not match"))
                end
                java = record["pvalues"]["tukey"]
                if !isnothing(java)
                    for (pair, p) in ours["pvalues"]
                        z = distance(p, java[pair], trials)
                        compared += 1
                        largest = max(largest, z)
                        if z > margin
                            outside += 1
                        end
                    end
                end
            end
        end
    end

    msg =
        "$compared pairs compared; $outside beyond $margin errors; " *
        "largest $(round(largest; digits = 2))"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(parsed["run"], parsed["trials"], parsed["margin"])
end
