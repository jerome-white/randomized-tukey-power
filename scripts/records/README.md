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

# The randomized Tukey HSD from the library

```bash
julia --project=. --threads=auto scripts/records/tukey.jl \
    --run RUN --trials 100000 --seed SEED
```

Computes the randomized Tukey HSD's p-values for every simulation of a
run made with `-R`, from its recorded scores, with RandomizedTukeyHSD.jl
instead of the authors' Java (issue #56). For each record file it writes
its counterpart under `tukey/`, with the same path below it, for
example `tukey/MAP/systems-3/topics-10/step-0.005.jsonl.gz`: one line per
run and simulation, holding the record's `metric`, `alpha`, `step`,
`run` and `simulation`, to join on, and `pvalues`, the p-value of every
pair keyed as the record keys its pairs (`"a,b"`).

- `--trials` is the number of permutations per simulation; the authors
  use 100,000.
- `--seed` is the base seed. Each simulation's generator is seeded with
  the first 8 bytes of the SHA-256 of the base seed and the simulation's
  metric, alpha, step, run and number, so the output does not depend on
  the order the simulations are taken in, the number of threads, or the
  Julia version.

It writes `tukey.json` beside `run.json`, with the commit, the library's
version, the trials, the seed, the number of threads and simulations,
and the start and finish times. It stops rather than overwrite an
output.

# Comparing with the authors' p-values

```bash
julia --project=. scripts/records/compare-tukey.jl \
    --run RUN --trials 100000 --margin 3
```

Where a run's records hold the authors' Java p-values (made without
`-Dtukey=false`), compares them pair by pair with the library's, as issue
#19 did for one matrix: two p-values from `--trials` permutations each
agree if they differ by at most `--margin` standard errors of their
difference, `sqrt(2 p (1 - p) / B)` at their mean `p`. It reports the
pairs compared, how many fall beyond the margin, and the largest
difference.
