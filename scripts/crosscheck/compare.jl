# Cross-check of the authors' randomized Tukey HSD against the library
# (issue #19), step 3 of 3: compare the two sets of p-values.
#
#     julia --project=. scripts/crosscheck/compare.jl \
#         --pvalues-julia PATH --pvalues-java PATH --permutations B \
#         --margin M
#
# Reads the two p-value files (system1, system2, pvalue), prints the
# comparison as CSV, one line per pair, and logs the verdict to standard
# error. The rule, fixed on the issue before the run: with p the mean of
# the two p-values and B the number of permutations, the standard error of
# their difference is sqrt(2 p (1 - p) / B); they agree if every pair is
# within M standard errors (run.sh sets 3), and a pair whose p-values are
# both 0 agrees. The column `count`, min(p, 1 - p) B, says how many
# permutations the rarer outcome rests on; the normal approximation behind
# the rule needs it in the hundreds.

using ArgParse
using CSV
using Logging

"""Single pair comparison result between Julia and Java p-values."""
Base.@kwdef struct ComparisonRow
    system1::String
    system2::String
    julia::Float64
    java::Float64
    count::Int
    stderr::Float64
    z::Float64
    agree::Bool
end

"""Parsed p-value lookup map and ordered pair entries from one CSV."""
struct PValueData
    pvalues::Dict{Set{String},Float64}
    entries::Vector{Tuple{String,String,Float64}}
end

function parse_cli(args)
    s = ArgParseSettings(description = "Compare Julia and Java p-values.")
    @add_arg_table! s begin
        "--pvalues-julia"
        help = "Path to pvalues-julia.csv"
        required = true
        arg_type = String

        "--pvalues-java"
        help = "Path to pvalues-java.csv"
        required = true
        arg_type = String

        "--permutations"
        help = "Number of permutations"
        required = true
        arg_type = Int

        "--margin"
        help = "Standard-error agreement threshold"
        required = true
        arg_type = Int
    end

    return parse_args(args, s)
end

function read_pvalues(path::AbstractString)
    entries = Tuple{String,String,Float64}[]
    pvalues = Dict{Set{String},Float64}()

    for row in CSV.File(path; types = [String, String, Float64])
        s1 = String(row.system1)
        s2 = String(row.system2)
        p = Float64(row.pvalue)
        push!(entries, (s1, s2, p))

        s = Set((s1, s2))
        pvalues[s] = p
    end

    return PValueData(pvalues, entries)
end

function compare_pair(
    s1::String,
    s2::String,
    p_java::Float64,
    p_julia::Float64,
    permutations::Int,
    margin::Int,
)
    p = (p_java + p_julia) / 2
    count = round(Int, min(p, 1 - p) * permutations)
    se = sqrt(2 * p * (1 - p) / permutations)
    z = iszero(se) ? 0.0 : (p_julia - p_java) / se
    agree = abs(z) <= margin

    return ComparisonRow(;
        system1 = s1,
        system2 = s2,
        julia = p_julia,
        java = p_java,
        count,
        stderr = se,
        z,
        agree,
    )
end

function compare_pvalues(
    julia_map::Dict{Set{String},Float64},
    java_entries::Vector{Tuple{String,String,Float64}},
    permutations::Int,
    margin::Int = 3,
)
    if length(java_entries) != length(julia_map)
        throw(ErrorException("the two files have different pairs"))
    end

    rows = ComparisonRow[]
    for (s1, s2, p_java) in java_entries
        s = Set((s1, s2))
        p_julia = julia_map[s]
        row = compare_pair(s1, s2, p_java, p_julia, permutations, margin)
        push!(rows, row)
    end

    return rows
end

function write_csv_stdout(rows::Vector{ComparisonRow})
    buf = IOBuffer()
    CSV.write(buf, rows)
    print(stdout, String(take!(buf)))

    return nothing
end

function log_summary(rows::Vector{ComparisonRow}, margin::Int)
    agreed = count(r -> r.agree, rows)
    verdict = agreed == length(rows) ? "agree" : "disagree"
    msg = "$agreed of $(length(rows)) pairs within $margin errors: $verdict"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end

    return nothing
end

function main(
    julia_path::AbstractString,
    java_path::AbstractString,
    permutations::Int,
    margin::Int,
)
    julia_data = read_pvalues(julia_path)
    java_data = read_pvalues(java_path)

    rows = compare_pvalues(
        julia_data.pvalues,
        java_data.entries,
        permutations,
        margin,
    )
    write_csv_stdout(rows)
    log_summary(rows, margin)

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(
        parsed["pvalues-julia"],
        parsed["pvalues-java"],
        parsed["permutations"],
        parsed["margin"],
    )
end
