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

"""One record file's simulations, read once: their cell size and step,
the pairs' distances, each procedure's adjusted p-values (a row per
pair, a column per simulation), and the authors' recorded decision per
procedure and simulation (nothing where they did not compute it)."""
struct Simulations
    cell::Cell
    step::Float64
    distances::Vector{Int}
    adjusted::Dict{String,Matrix{Float64}}
    authors::Dict{String,Vector{Union{Int,Nothing}}}
end

"""A system's shift multiplier, from its name in the records: the name
itself, or the part before "#" for a repeated multiplier ("0#2")."""
multiplier(name::AbstractString) = parse(Float64, first(split(name, '#')))

"""The distance between a pair's systems, from its key "a,b": the
difference of their multipliers, 0 for two equal systems."""
function distance(pair::AbstractString)
    (a, b) = multiplier.(split(pair, ','))

    return round(Int, abs(b - a))
end

"""One record file of a run as Simulations, for the procedures `tests`
(all twelve unless given). The pairs keep the opening record's order in
every simulation."""
function load(
    ::Type{Simulations},
    run::AbstractString,
    file::AbstractString,
    tests = [x.name for x in procedures()],
)
    chosen = filter(x -> x.name in tests, procedures())
    collected = Dict(x.name => Vector{Float64}[] for x in chosen)
    authors = Dict(x.name => Union{Int,Nothing}[] for x in chosen)
    opening = nothing
    each_simulation(run, file) do record, library
        if isnothing(opening)
            opening = (
                cell = Cell(record),
                step = record["step"],
                pairs = collect(keys(record["pvalues"]["ttest"])),
            )
        end
        for p in chosen
            raw = raw_pvalues(p, record, library, opening.pairs)
            push!(collected[p.name], adjusted(p, raw))
            push!(authors[p.name], record["authors"][p.name])
        end
    end

    matrices = Dict{String,Matrix{Float64}}()
    for (name, values) in collected
        matrices[name] = reduce(hcat, values)
    end

    return Simulations(
        opening.cell,
        opening.step,
        distance.(opening.pairs),
        matrices,
        authors,
    )
end
