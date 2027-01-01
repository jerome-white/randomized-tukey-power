# The thresholds a procedure rejects at: alpha for every procedure, or
# each procedure's own, calibrated by thresholds.jl. In the Power module.
# See README.md.

"""Where each procedure rejects: a pair is rejected when its adjusted
p-value is at most the procedure's threshold in the cell size."""
abstract type Thresholds end

"""Every procedure at one level, alpha."""
struct Alpha <: Thresholds
    level::Float64
end

"""Each procedure's own threshold in each cell size, from
thresholds.csv: the threshold (-Inf, rejecting nothing, where the
procedure is not calibratable) and its status (calibrated, below floor,
not calibratable)."""
struct Calibrated <: Thresholds
    table::DataFrame
    limits::Dict{Tuple{Cell,String},Float64}
    statuses::Dict{Tuple{Cell,String},String}
end

function Calibrated(table::DataFrame)
    limits = Dict{Tuple{Cell,String},Float64}()
    statuses = Dict{Tuple{Cell,String},String}()
    for row in eachrow(table)
        limits[(Cell(row), row.test)] = coalesce(row.threshold, -Inf)
        statuses[(Cell(row), row.test)] = row.status
    end

    return Calibrated(table, limits, statuses)
end

"""thresholds.csv, as written by thresholds.jl."""
load(::Type{Calibrated}, path::AbstractString) = Calibrated(read_table(path))

"""The thresholds a script's options name: alpha, or a thresholds.csv."""
thresholds(alpha::Real, path::Nothing) = Alpha(alpha)
function thresholds(alpha::Nothing, path::AbstractString)
    return load(Calibrated, path)
end

"""A procedure's threshold in a cell size."""
limit(t::Alpha, cell::Cell, test::AbstractString) = t.level
function limit(t::Calibrated, cell::Cell, test::AbstractString)
    return t.limits[(cell, test)]
end

"""A procedure's status in a cell size at its calibrated threshold:
calibrated, below floor or not calibratable."""
function status(t::Calibrated, cell::Cell, test::AbstractString)
    return t.statuses[(cell, test)]
end

"""A CSV file as a data frame."""
read_table(path::AbstractString) = DataFrame(CSV.File(path))
