# Calibrating a threshold on a run's simulations at step 0, for
# thresholds.jl and bootstrap.jl, in the Power module.
# See README.md.

using DataFrames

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

"""One procedure's threshold in one cell size, the FWER it achieves and
that FWER's Monte Carlo error, and the plan's status: calibrated, below
the floor (not at equal achieved error), or not calibratable."""
function threshold_row(smallest::AbstractVector, level::Real, floor::Real)
    n = length(smallest)
    threshold = calibrated(smallest, level)
    if ismissing(threshold)
        return (
            n = n,
            threshold = missing,
            fwer = missing,
            mc_error = missing,
            status = "not calibratable",
        )
    end

    rejects = smallest .<= threshold
    fwer = mean(rejects)
    status = if fwer < floor
        "below floor"
    else
        "calibrated"
    end

    return (
        n = n,
        threshold = threshold,
        fwer = fwer,
        mc_error = std(rejects) / sqrt(n),
        status = status,
    )
end

"""Each procedure's threshold in each cell size of the calibration run,
a line each, the cell sizes in order."""
function threshold_table(calibration::Calibration, level::Real, floor::Real)
    rows = NamedTuple[]
    for cell in calibration.cells
        table = calibration.tables[cell]
        for test in names(table)
            push!(
                rows,
                (
                    columns(cell)...,
                    test = test,
                    threshold_row(table[!, test], level, floor)...,
                ),
            )
        end
    end

    return DataFrame(rows)
end
