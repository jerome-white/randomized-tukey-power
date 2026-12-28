# Check a run's simulation records against its per-run files (issue #58).
# See README.md.

using ArgParse
using CodecZlib
using CSV
using JSON
using Logging
using Printf

function parse_cli(args)
    s = ArgParseSettings(description = "Check a run's simulation records.")
    @add_arg_table! s begin
        "--run"
        help = "Folder of one run of scripts/reduced/run.sh, made with -R"
        required = true
        arg_type = String
    end

    return parse_args(args, s)
end

"""How many hypotheses a procedure rejects at `alpha`, as the authors'
code decides it (`*Correction.java` and `SystemModel.java` at `e6bcc5c`)."""
function rejected(procedure::AbstractString, p::Vector{Float64}, alpha)
    m = length(p)
    sorted = sort(p)
    if procedure == "Unadjusted"
        return count(x -> x <= alpha, p)
    elseif procedure == "Bonferroni"
        return count(x -> x <= alpha / m, p)
    elseif procedure == "Holm"
        n = 0
        for (i, x) in enumerate(sorted)
            if x > alpha / (m - i + 1)
                break
            end
            n += 1
        end
        return n
    elseif procedure in ("BH", "BY")
        c = procedure == "BY" ? m * sum(x -> 1 / x, 1:m) : m
        for i in m:-1:1
            if sorted[i] <= alpha * i / c
                return i
            end
        end
        return 0
    end
    throw(ArgumentError("unknown procedure $procedure"))
end

"""The authors' decision from a number of rejections (`computeMetric`):
at step 0 whether any was rejected, at other steps whether all were."""
function decision(n, m, step)
    result = step == 0 ? n > 0 : n == m
    return Int(result)
end

"""Our decision for each of the authors' twelve tests, from a record's
p-values; `nothing` for a test whose p-values were not computed."""
function decisions(record)
    pvalues = record["pvalues"]
    alpha = record["alpha"]
    step = record["step"]
    ours = Dict{String,Union{Int,Nothing}}()
    for (base, suffix) in (("ttest", "TTest"), ("wilcoxon", "Wilcoxon"))
        p = Float64.(collect(values(pvalues[base])))
        for procedure in ("Unadjusted", "Bonferroni", "Holm", "BH", "BY")
            n = rejected(procedure, p, alpha)
            ours[procedure*suffix] = decision(n, length(p), step)
        end
    end
    for (base, test) in (("tukey", "Tukey"), ("anova", "ANOVA"))
        if isnothing(pvalues[base])
            ours[test] = nothing
        else
            p = Float64.(collect(values(pvalues[base])))
            n = rejected("Unadjusted", p, alpha)
            ours[test] = decision(n, length(p), step)
        end
    end

    return ours
end

"""Every record file of a run, with the cell size and step its path names."""
function record_files(run::AbstractString)
    folder = joinpath(run, "records")
    if !isdir(folder)
        throw(ErrorException("no records in $run (made without -R?)"))
    end
    files = String[]
    for (root, _, names) in walkdir(folder)
        for name in names
            if endswith(name, ".jsonl.gz")
                push!(files, joinpath(root, name))
            end
        end
    end

    return sort(files)
end

"""The per-run file's rates, by test, for a record's run, cell and step."""
function rates(run::AbstractString, record, systems, topics)
    prefix = @sprintf(
        "logreg_trec8_alpha-%.2f_%s_systems-%d_topics-%d_sims_",
        record["alpha"],
        record["metric"],
        systems,
        topics,
    )
    folders = filter(x -> startswith(x, prefix), readdir(run))
    if length(folders) != 1
        throw(ErrorException("no single folder $prefix* in $run"))
    end
    name = @sprintf("%s-es-%.3f.tsv", record["run"], record["step"])
    # A header and one row of rates; only fails if there is not one row.
    row = only(CSV.File(joinpath(run, only(folders), name); delim = '\t'))

    return Dict(String(k) => Float64(row[k]) for k in propertynames(row))
end

function main(run::AbstractString)
    records = 0
    disagreements = 0
    # Per file and run: the number of simulations and each test's sum.
    sums = Dict{Tuple{String,String},Dict{String,Int}}()
    examples = Dict{Tuple{String,String},Any}()

    for file in record_files(run)
        stream = GzipDecompressorStream(open(file))
        for line in eachline(stream)
            record = JSON.parse(line)
            records += 1
            ours = decisions(record)
            for (test, theirs) in record["authors"]
                if ours[test] != theirs
                    disagreements += 1
                    simulation = record["simulation"]
                    @warn "decision differs" file record["run"] simulation test
                end
            end
            key = (file, record["run"])
            if !haskey(sums, key)
                sums[key] = Dict{String,Int}("simulations" => 0)
                examples[key] = record
            end
            total = sums[key]
            total["simulations"] += 1
            for (test, theirs) in record["authors"]
                if !isnothing(theirs)
                    total[test] = get(total, test, 0) + theirs
                end
            end
        end
        close(stream)
    end

    compared = 0
    differing = 0
    for (key, total) in sums
        record = examples[key]
        systems = length(record["scores"])
        topics = length(record["topics"])
        expected = rates(run, record, systems, topics)
        for (test, rejections) in total
            if test != "simulations"
                compared += 1
                mean = rejections / total["simulations"]
                if abs(mean - expected[test]) > 1e-12
                    differing += 1
                    @warn "rate differs" key test mean expected[test]
                end
            end
        end
    end

    msg =
        "$records records, " *
        "$disagreements decisions not reproduced; " *
        "$compared rates compared, " *
        "$differing differ"
    with_logger(ConsoleLogger(stderr, Logging.Info)) do
        @info msg
    end
    if disagreements > 0 || differing > 0
        exit(1)
    end

    return nothing
end

if abspath(PROGRAM_FILE) == @__FILE__
    parsed = parse_cli(ARGS)
    main(parsed["run"])
end
