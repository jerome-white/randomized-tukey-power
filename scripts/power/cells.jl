# A cell size: the metric, the number of systems and of topics, in the
# Power module. See README.md.

"""A cell size of the grid: the metric and the numbers of systems and
topics. Every simulation of a cell size, at any step, shares it."""
struct Cell
    metric::String
    systems::Int
    topics::Int
end

"""The cell size of a simulation's record."""
function Cell(record::AbstractDict)
    return Cell(
        record["metric"],
        length(record["scores"]),
        length(record["topics"]),
    )
end

"""The cell size of a table's row, from its metric, systems and topics
columns."""
function Cell(row::Union{DataFrameRow,NamedTuple})
    return Cell(row.metric, row.systems, row.topics)
end

"""The columns that name a cell size in a table."""
cell_columns() = [:metric, :systems, :topics]

"""A cell size as the leading columns of a table's row."""
function columns(cell::Cell)
    return (metric = cell.metric, systems = cell.systems, topics = cell.topics)
end

"""A cell size's metric, systems and topics, in that order."""
key(cell::Cell) = (cell.metric, cell.systems, cell.topics)

"""Cell sizes in order of metric, systems and topics."""
Base.isless(a::Cell, b::Cell) = isless(key(a), key(b))
