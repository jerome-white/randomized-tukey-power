# The errors a comparison is judged by: the paired Monte Carlo error
# alone, or with the calibrated thresholds' own uncertainty from
# bootstrap.jl. In the Power module. See README.md.

"""How each comparison's error is taken."""
abstract type Errors end

"""The paired Monte Carlo error of the difference alone."""
struct Paired <: Errors end

"""The paired error with the bootstrap of the calibrated thresholds:
each step's variance, with the difference at the full-sample thresholds,
and the covariances between steps."""
struct Bootstrapped <: Errors
    variances::DataFrame
    covariances::DataFrame
end

"""bootstrap.csv and covariance.csv, as written by bootstrap.jl."""
function load(
    ::Type{Bootstrapped},
    variances::AbstractString,
    covariances::AbstractString,
)
    return Bootstrapped(read_table(variances), read_table(covariances))
end

"""The errors a script's options name: paired without a bootstrap,
bootstrapped with both of its files, and an error with only one."""
errors(variances::Nothing, covariances::Nothing) = Paired()
function errors(variances::AbstractString, covariances::AbstractString)
    return load(Bootstrapped, variances, covariances)
end
function errors(variances, covariances)
    throw(ArgumentError("--bootstrap and --covariance go together"))
end
