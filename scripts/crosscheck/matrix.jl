# Cross-check of the authors' randomized Tukey HSD against the library
# (issue #19), step 1 of 3: write the score matrix and the library's
# p-values on it.
#
#     julia --project=. scripts/crosscheck/matrix.jl --trials N \
#         [--seed S] [--topics T] [--matrix-csv PATH]
#
# Generates a score matrix of T topics (default 50) and five systems from
# seed S (default 19), and writes it to PATH if given (topics in rows,
# systems in columns, one header line of system names). Prints the
# library's p-value for every pair of systems as CSV (system1, system2,
# pvalue), from N trials with seed S + 1, and logs the time taken to
# standard error. The matrix and the p-values are determined by S.

using ArgParse
using CSV
using Logging
using Random
using RandomizedTukeyHSD
using Tables

"""Single pairwise Tukey test result row for CSV export."""
struct PValueRow
    system1::String
    system2::String
    pvalue::Float64
end

function parse_cli(args)
    s = ArgParseSettings(
        description = "Generate synthetic scores and run RandomizedTukeyHSD.",
    )
    @add_arg_table! s begin
        "--trials"
        help = "Number of fixed trials"
        required = true
        arg_type = Int

        "--seed"
        help = "Random seed"
        default = 19
        arg_type = Int

        "--topics"
        help = "Number of topics"
        default = 50
        arg_type = Int

        "--matrix-csv"
        help = "Optional path to write score matrix CSV"
        default = nothing
        arg_type = Union{Nothing,String}
    end

    return parse_args(args, s)
end

function generate_scores(
    rng::AbstractRNG,
    topics::Int,
    offsets::Vector{Float64},
)
    # Per-topic difficulty, plus a per-system offset, plus noise,
    # clipped to [0, 1] like average precision.
    difficulty = 0.1 .+ 0.6 .* rand(rng, topics)
    noise = 0.1 .* randn(rng, topics, length(offsets))

    return clamp.(difficulty .+ offsets' .+ noise, 0.0, 1.0)
end

function write_matrix_csv(
    path::AbstractString,
    scores::Matrix{Float64},
    systems::Vector{String},
)
    mkpath(dirname(abspath(path)))
    tbl = Tables.table(scores; header = Symbol.(systems))
    CSV.write(path, tbl)

    return nothing
end

function build_pvalue_rows(results)
    rows = PValueRow[]

    for r in results
        row = PValueRow(
            string(r.treatment1),
            string(r.treatment2),
            Float64(r.pvalue),
        )
        push!(rows, row)
    end

    return rows
end

function write_csv_stdout(rows::Vector{PValueRow})
    buf = IOBuffer()
    CSV.write(buf, rows)
    print(stdout, String(take!(buf)))

    return nothing
end

function log_elapsed(trials::Int, elapsed::Float64)
    msg = "library: $trials trials in $(round(elapsed; digits = 1)) s"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end

    return nothing
end

function main(
    trials::Int,
    seed::Int,
    topics::Int,
    matrix_csv::Union{Nothing,String},
)
    offsets = [0.0, 0.01, 0.02, 0.04, 0.08]
    systems = ["s$i" for i in eachindex(offsets)]

    scores = generate_scores(Xoshiro(seed), topics, offsets)
    if matrix_csv !== nothing
        write_matrix_csv(matrix_csv, scores, systems)
    end

    problem = RandomizedTukeyProblem(scores; treatments = systems)
    elapsed = @elapsed begin
        results = solve(problem, FixedTrials(trials); rng = Xoshiro(seed + 1))
    end

    rows = build_pvalue_rows(results)
    write_csv_stdout(rows)
    log_elapsed(trials, elapsed)

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(
        parsed["trials"],
        parsed["seed"],
        parsed["topics"],
        parsed["matrix-csv"],
    )
end
