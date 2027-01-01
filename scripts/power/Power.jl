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
include("errors.jl")
include("rules.jl")

export Procedure
export procedures
export adjusted
export competitors
export Cell
export cell_columns
export columns
export record_files
export Simulations
export load
export Thresholds
export Alpha
export Calibrated
export thresholds
export limit
export status
export read_table
export rejected
export per_simulation
export calibrated
export Calibration
export threshold_table
export Errors
export Paired
export Bootstrapped
export errors
export Rules
export judged_step
export adjacent

end
