# The twelve procedures of the authors' simulation, as adjusted p-values
# (issues #39 and #40). See README.md.
#
# A procedure at threshold t rejects the pairs whose adjusted p-value is
# at most t. At t = alpha this is the authors' decision
# (`*Correction.java` and `SystemModel.java` at `e6bcc5c`); at another t,
# it is the same procedure run at level t.

# Only the names used: MultipleTesting also exports combine, which would
# clash with DataFrames' in the scripts that include this file.
using MultipleTesting:
    adjust,
    Bonferroni,
    BenjaminiHochberg,
    BenjaminiYekutieli,
    Holm,
    PValueAdjustment

"""One procedure: its name in the authors' per-run files, the test whose
raw p-values it adjusts (a key of the records' pvalues, or "tukey"), and
its correction (nothing for none)."""
struct Procedure
    name::String
    base::String
    correction::Union{PValueAdjustment,Nothing}
end

"""The twelve, in the order of the authors' per-run files."""
function procedures()
    corrections = (
        "Unadjusted" => nothing,
        "Bonferroni" => Bonferroni(),
        "Holm" => Holm(),
        "BH" => BenjaminiHochberg(),
        "BY" => BenjaminiYekutieli(),
    )
    list = Procedure[]
    for (name, correction) in corrections
        push!(list, Procedure(name * "TTest", "ttest", correction))
    end
    push!(list, Procedure("Tukey", "tukey", nothing))
    for (name, correction) in corrections
        push!(list, Procedure(name * "Wilcoxon", "wilcoxon", correction))
    end
    push!(list, Procedure("ANOVA", "anova", nothing))

    return list
end

"""A procedure's adjusted p-values, in the order of `p`: `p` itself
without a correction, else MultipleTesting's adjustment."""
function adjusted(procedure::Procedure, p::Vector{Float64})
    return if isnothing(procedure.correction)
        copy(p)
    else
        adjust(p, procedure.correction)
    end
end

"""The competitors the randomized Tukey HSD is judged against (README
section 8, "Power at equal achieved error and per pair")."""
competitors() = (
    "HolmTTest",
    "HolmWilcoxon",
    "BHWilcoxon",
    "BonferroniTTest",
)
