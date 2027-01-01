# The plan's rules for judging (README section 8), shared by judge.jl
# and near-zero.jl. In the Power module. See README.md.

"""The plan's rules (README section 8): the Monte Carlo errors a
difference must exceed, the power floor and ceiling, and the largest
step judged."""
struct Rules
    margin::Float64
    power::Float64
    ceiling::Float64
    max_step::Float64
end

"""Whether a step is judged: above 0 and at most the largest step."""
judged_step(step::Real, max_step::Real) = 0 < step <= max_step + 1e-9
judged_step(step::Real, rules::Rules) = judged_step(step, rules.max_step)

"""Whether some two adjacent steps both satisfy f."""
function adjacent(f, classes::AbstractVector)
    for i in 1:(length(classes) - 1)
        if f(classes[i]) && f(classes[i + 1])
            return true
        end
    end

    return false
end
