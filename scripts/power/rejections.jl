# Power at a threshold: the one place a procedure's adjusted p-values
# become rejections and measures. In the Power module. See README.md.

"""A procedure's rejections in a file's simulations at its threshold:
a row per pair, a column per simulation."""
function rejected(s::Simulations, test::AbstractString, t::Thresholds)
    return s.adjusted[test] .<= limit(t, s.cell, test)
end

"""At least one pair rejected, per simulation: the FWER at step 0,
any-pair power above it."""
any_rejected(r::AbstractMatrix{Bool}) = vec(any(r; dims = 1))

"""Every pair rejected, per simulation: complete power."""
all_rejected(r::AbstractMatrix{Bool}) = vec(all(r; dims = 1))

"""The share of pairs rejected, per simulation: per-pair power."""
share_rejected(r::AbstractMatrix{Bool}) = vec(mean(r; dims = 1))

"""What each measure counts in a simulation."""
const MEASURES = Dict(
    "fwer" => any_rejected,
    "any" => any_rejected,
    "complete" => all_rejected,
    "per_pair" => share_rejected,
)

"""One measure per simulation, as numbers: fwer (at step 0), complete,
any or per_pair."""
function per_simulation(r::AbstractMatrix{Bool}, measure::AbstractString)
    return Float64.(MEASURES[measure](r))
end
