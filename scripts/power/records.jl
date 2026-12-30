# Reading a run's records and the library's p-values, for the power
# scripts. See README.md.

using CodecZlib
using JSON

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

"""Every record file of a run, by its path below records/."""
function record_files(run::AbstractString)
    folder = joinpath(run, "records")
    files = String[]
    for (root, _, names) in walkdir(folder)
        for name in filter(x -> endswith(x, ".jsonl.gz"), names)
            push!(files, relpath(joinpath(root, name), folder))
        end
    end

    return files
end

"""A procedure's raw p-values in one simulation, in the order of
`pairs`: the library's for the randomized Tukey HSD, the record's for
the others."""
function raw_pvalues(
    p::Procedure,
    record::AbstractDict,
    library::AbstractDict,
    pairs::AbstractVector,
)
    source = if p.base == "tukey"
        library["pvalues"]
    else
        record["pvalues"][p.base]
    end

    return Float64[source[y] for y in pairs]
end
