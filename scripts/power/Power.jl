# The types and methods the power scripts share (issues #39, #40, #71
# and #76): each script loads this module and is a command-line wrapper
# around it. See README.md.

module Power

include("procedures.jl")
include("records.jl")
include("calibration.jl")

export Procedure
export procedures
export adjusted
export competitors
export record_files
export each_simulation
export raw_pvalues
export smallest_file
export calibrated

end
