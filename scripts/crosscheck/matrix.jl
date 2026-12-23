# Cross-check of the authors' randomized Tukey HSD against the library
# (issue #19), step 1 of 3: write the score matrix and the library's
# p-values on it.
#
#     julia --project=. scripts/crosscheck/matrix.jl OUTPUT PERMUTATIONS
#
# Writes `matrix.csv` (topics in rows, systems in columns, one header line of
# system names) and `pvalues-julia.csv` (one line per pair of systems) to the
# directory OUTPUT, the p-values from PERMUTATIONS trials. The matrix and the
# p-values are determined by the seeds below.

using Random
using RandomizedTukeyHSD

function main(output, trials)
    seed = 19
    topics = 50
    offsets = [0.0, 0.01, 0.02, 0.04, 0.08]
    systems = ["s$i" for i in eachindex(offsets)]

    # Per-topic difficulty, plus a per-system offset, plus noise, clipped to
    # [0, 1] like average precision.
    rng = Xoshiro(seed)
    difficulty = 0.1 .+ 0.6 .* rand(rng, topics)
    noise = 0.1 .* randn(rng, topics, length(offsets))
    scores = clamp.(difficulty .+ offsets' .+ noise, 0.0, 1.0)

    mkpath(output)
    open(joinpath(output, "matrix.csv"), "w") do io
        println(io, join(systems, ","))
        for row in eachrow(scores)
            println(io, join(string.(row), ","))
        end
    end

    problem = RandomizedTukeyProblem(scores; treatments=systems)
    elapsed = @elapsed begin
        results = solve(problem, FixedTrials(trials); rng=Xoshiro(seed + 1))
    end
    open(joinpath(output, "pvalues-julia.csv"), "w") do io
        println(io, "system1,system2,pvalue")
        for r in results
            println(io, join((r.treatment1, r.treatment2, r.pvalue), ","))
        end
    end
    println(stderr, "library: $trials trials in $(round(elapsed; digits=1)) s")

    return nothing
end

if length(ARGS) != 2
    throw(ArgumentError("usage: matrix.jl OUTPUT PERMUTATIONS"))
end
main(ARGS[1], parse(Int, ARGS[2]))
