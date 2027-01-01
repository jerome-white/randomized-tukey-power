# The types and methods the power scripts share (issues #39, #40, #71
# and #76): each script loads this module and is a command-line wrapper
# around it. See README.md.

module Power

using CSV
using DataFrames
using Statistics

include("procedures.jl")
include("cells.jl")
include("records.jl")
include("limits.jl")
include("rejections.jl")
include("calibration.jl")

export Procedure
export procedures
export adjusted
export competitors
export Cell
export cell_columns
export columns
export record_files
export each_simulation
export raw_pvalues
export Simulations
export load
export Thresholds
export Alpha
export Calibrated
export thresholds
export limit
export read_table
export rejected
export per_simulation
export smallest_file
export calibrated
export Calibration

end
