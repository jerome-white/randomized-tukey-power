# Checking records

```bash
julia --project=. scripts/records/check.jl --run RUN
```

Checks the simulation records of one run of
[../reduced/run.sh](../reduced/run.sh), made with `-R`, against the
run's per-run files (issue #58). RUN (`--run`) is the run's folder, for
example `results/reduced/YYYYMMDD-HHMMSS`. The records' format is
described in [../reduced/README.md](../reduced/README.md), "Records".

Two checks, over every record file of the run:

1. **Decisions.** From each record's p-values, the script decides each of
   the authors' twelve tests as their code does: Bonferroni, Holm,
   Benjamini-Hochberg and Benjamini-Yekutieli on the t-test's and the
   Wilcoxon test's p-values, and alpha alone on those of the randomized
   Tukey HSD and ANOVA with Tukey; then, at step 0, whether any pair was
   rejected and, at other steps, whether all were (`computeMetric` and
   the `*Correction.java` files at `e6bcc5c`). Every decision must equal
   the one the record holds in `authors`. A test whose p-values are null,
   not computed, is not checked.
2. **Rates.** For each run, cell size and step, the mean of the recorded
   decisions over the run's simulations must equal the rates in the
   per-run file of the same run.

So the records hold what the authors' code computed, and the
corrections applied afterwards to the recorded p-values are the
authors'. A summary goes to standard error, with a warning for each
difference; the script exits with 1 if there is any.
