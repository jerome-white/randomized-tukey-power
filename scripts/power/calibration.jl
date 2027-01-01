# Calibrating a threshold on a run's simulations at step 0, for
# thresholds.jl and bootstrap.jl, in the Power module.
# See README.md.

using DataFrames

"""Each procedure's smallest adjusted p-value in each simulation at step
0 of one record file, with the file's cell size and the simulation it
comes from; nothing if the file holds no simulation at step 0."""
function smallest_file(run::AbstractString, file::AbstractString)
    rows = NamedTuple[]
    each_simulation(run, file) do record, library
        if record["step"] == 0
            pairs = collect(keys(record["pvalues"]["ttest"]))
            for p in procedures()
                raw = raw_pvalues(p, record, library, pairs)
                push!(
                    rows,
                    (
                        systems = length(record["scores"]),
                        topics = length(record["topics"]),
                        simulation = (record["run"], record["simulation"]),
                        test = p.name,
                        smallest = minimum(adjusted(p, raw)),
                    ),
                )
            end
        end
    end

    return DataFrame(rows)
end

"""The largest observed value of `smallest` at which the share of
simulations with a smallest adjusted p-value at most that value is at
most `level`; missing if there is none. Ties are why the share is taken
at observed values, not at a quantile (README section 8)."""
function calibrated(smallest::AbstractVector{<:Real}, level::Real)
    # searchsortedlast counts the simulations at or below a value, and
    # needs the values sorted.
    sorted = sort(smallest)
    threshold = missing
    for v in unique(sorted)
        if searchsortedlast(sorted, v) / length(sorted) > level
            break
        end
        threshold = v
    end

    return threshold
end

"""A procedure's smallest adjusted p-value in each of a file's
simulations: it rejects some pair at a threshold exactly when this is at
most the threshold."""
function smallest(s::Simulations, test::AbstractString)
    return vec(minimum(s.adjusted[test]; dims = 1))
end

"""The calibration run: per cell size, each procedure's smallest
adjusted p-value in each simulation at step 0 (a row per simulation, a
column per procedure); and the cell sizes in sorted order, so that
resamples draw from them in the same order on every machine."""
struct Calibration
    tables::Dict{Cell,DataFrame}
    cells::Vector{Cell}
end

"""A run's simulations at step 0 as a Calibration, for the procedures
`tests` (all twelve unless given)."""
function load(
    ::Type{Calibration},
    run::AbstractString,
    tests = [x.name for x in procedures()],
)
    files = record_files(run)
    loaded = Vector{Simulations}(undef, length(files))
    Threads.@threads for i in eachindex(files)
        loaded[i] = load(Simulations, run, files[i], tests)
    end

    parts = Dict{Cell,Vector{DataFrame}}()
    for s in filter(x -> x.step == 0, loaded)
        table = DataFrame([x => smallest(s, x) for x in tests])
        push!(get!(parts, s.cell, DataFrame[]), table)
    end
    tables = Dict(cell => reduce(vcat, x) for (cell, x) in parts)
    # Sorted, so that the resamples draw from the cell sizes in the same
    # order on every machine.
    cells = sort(collect(keys(tables)))

    return Calibration(tables, cells)
end
