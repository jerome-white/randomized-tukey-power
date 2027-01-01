# Calibrating a threshold on a run's simulations at step 0, for
# thresholds.jl and bootstrap.jl. Needs procedures.jl and records.jl.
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
