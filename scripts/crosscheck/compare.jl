# Cross-check of the authors' randomized Tukey HSD against the library
# (issue #19), step 3 of 3: compare the two sets of p-values.
#
#     julia --project=. scripts/crosscheck/compare.jl results/crosscheck
#
# Reads `pvalues-julia.csv` and `pvalues-java.csv` from the directory given,
# writes `comparison.csv` there and prints the verdict. The rule, fixed on
# the issue before the run: with p the mean of the two p-values and B the
# number of permutations, the standard error of their difference is
# sqrt(2 p (1 - p) / B); they agree if every pair is within three standard
# errors, and a pair whose p-values are both 0 agrees.

function main(directory)
    permutations = 100_000
    margin = 3

    julia = Dict{Set{String},Float64}()
    for line in readlines(joinpath(directory, "pvalues-julia.csv"))[2:end]
        fields = split(line, ",")
        julia[Set(fields[1:2])] = parse(Float64, fields[3])
    end

    rows = String["system1,system2,julia,java,stderr,z,agree"]
    agreed = 0
    lines = readlines(joinpath(directory, "pvalues-java.csv"))[2:end]
    for line in lines
        fields = split(line, ",")
        p_java = parse(Float64, fields[3])
        p_julia = julia[Set(fields[1:2])]
        p = (p_java + p_julia) / 2
        se = sqrt(2 * p * (1 - p) / permutations)
        z = se == 0 ? 0.0 : (p_julia - p_java) / se
        agree = abs(z) <= margin
        agreed += agree
        push!(
            rows,
            join((fields[1], fields[2], p_julia, p_java, se, z, agree), ","),
        )
    end
    if length(lines) != length(julia)
        throw(ErrorException("the two files have different pairs"))
    end

    write(joinpath(directory, "comparison.csv"), join(rows, "\n") * "\n")
    foreach(println, rows)
    verdict = agreed == length(lines) ? "agree" : "disagree"
    println("$agreed of $(length(lines)) pairs within $margin errors: $verdict")

    return nothing
end

if length(ARGS) != 1
    throw(ArgumentError("usage: compare.jl DIRECTORY"))
end
main(ARGS[1])
