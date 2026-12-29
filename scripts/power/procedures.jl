# The twelve procedures of the authors' simulation, as adjusted p-values
# (issues #39 and #40). See README.md.
#
# A procedure at threshold t rejects the pairs whose adjusted p-value is
# at most t. At t = alpha this is the authors' decision
# (`*Correction.java` and `SystemModel.java` at `e6bcc5c`); at another t,
# it is the same procedure run at level t.

"""One procedure: its name in the authors' per-run files, the test whose
raw p-values it adjusts (a key of the records' pvalues, or "tukey"), and
its correction."""
struct Procedure
    name::String
    base::String
    correction::String
end

"""The twelve, in the order of the authors' per-run files."""
function procedures()
    corrections = ("Unadjusted", "Bonferroni", "Holm", "BH", "BY")
    list = Procedure[]
    for correction in corrections
        push!(list, Procedure(correction * "TTest", "ttest", correction))
    end
    push!(list, Procedure("Tukey", "tukey", "Unadjusted"))
    for correction in corrections
        push!(list, Procedure(correction * "Wilcoxon", "wilcoxon", correction))
    end
    push!(list, Procedure("ANOVA", "anova", "Unadjusted"))

    return list
end

"""Adjusted p-values, in the order of `p`.

- Unadjusted: p itself.
- Bonferroni: m p.
- Holm, step down: for the i-th smallest, the largest (m - j + 1) p_(j)
  over j <= i.
- Benjamini-Hochberg, step up: for the i-th smallest, the smallest
  m p_(j) / j over j >= i.
- Benjamini-Yekutieli: as Benjamini-Hochberg with m times the harmonic
  number of m in place of m, as the authors compute it.

Each is capped at 1."""
function adjusted(correction::AbstractString, p::Vector{Float64})
    m = length(p)
    if correction == "Unadjusted"
        return copy(p)
    elseif correction == "Bonferroni"
        return min.(1.0, m .* p)
    end

    order = sortperm(p)
    sorted = p[order]
    result = similar(p)
    if correction == "Holm"
        running = 0.0
        for i in 1:m
            running = max(running, (m - i + 1) * sorted[i])
            result[order[i]] = min(1.0, running)
        end
    elseif correction in ("BH", "BY")
        c = correction == "BY" ? m * sum(x -> 1 / x, 1:m) : m
        running = 1.0
        for i in m:-1:1
            running = min(running, c * sorted[i] / i)
            result[order[i]] = min(1.0, running)
        end
    else
        throw(ArgumentError("unknown correction $correction"))
    end

    return result
end
