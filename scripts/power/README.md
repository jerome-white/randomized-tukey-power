# Power at alpha and at equal achieved error

The analyses of issues #39 and #40, by the plan in README section 8,
"Power at equal achieved error and per pair", from a run made with
records and the library's randomized Tukey HSD p-values
([../reduced/README.md](../reduced/README.md), "The runs for #39 and
#40").

## Running it

```bash
scripts/power/run.sh -r RUN -o OUTPUT
```

Runs `measures.jl` at alpha 0.05, then `judge.jl` with the plan's margin
(3), power floor (0.1), ceiling (0.95) and last step (0.15), set at the
top of the script, writing the three CSVs and a log (the date, the
commit, the run, and what both scripts report) to OUTPUT. The analysis
of run A at alpha is `results/power/alpha`, from
`-r results/reduced/20261229-005225`, made before the script wrote a
log.

## The procedures

[procedures.jl](procedures.jl), included by the scripts, lists the
authors' twelve procedures in the order of their per-run files: the
t-test and the Wilcoxon test unadjusted and with Bonferroni, Holm,
Benjamini-Hochberg and Benjamini-Yekutieli, the randomized Tukey HSD,
and ANOVA with Tukey. It turns each simulation's raw p-values into
adjusted p-values, with MultipleTesting.jl, so that a procedure at
threshold `t` rejects the pairs whose adjusted p-value is at most `t`:
at `t` = alpha the authors' decision, at another `t` the same procedure
at level `t`.

## Measures

```bash
julia --project=. --threads=auto scripts/power/measures.jl \
    --run RUN --alpha 0.05 --output OUTPUT
```

Reads every record file of RUN with its `tukey/` counterpart, one file
per thread, evaluates every procedure in every simulation, averages the
per-simulation values with DataFrames, and writes two CSVs to OUTPUT:

- `measures.csv`: one line per cell size, step, procedure and measure,
  with the number of simulations, the mean and its Monte Carlo error
  (the standard deviation over simulations over the square root of
  their number). The measures are the FWER at step 0 (`fwer`, at least
  one pair rejected) and, at the other steps, complete power
  (`complete`, every pair rejected), any-pair power (`any`) and
  per-pair power (`per_pair`, the share of pairs rejected), overall and,
  with `distance`, over the pairs whose systems' shift multipliers
  differ by that much.
- `comparisons.csv`: for each of the four competitors (the t-test and
  Wilcoxon with Holm, Wilcoxon with BH, the t-test with Bonferroni), the
  randomized Tukey HSD's mean (`tukey`), the competitor's (`other`),
  and their difference with the Monte Carlo error of the per-simulation
  difference, which allows for their being computed on the same
  simulations.

It checks the adjusted p-values at alpha against the authors' recorded
decisions, for every procedure but the randomized Tukey HSD, whose
p-values here are the library's; it exits with 1 if any differs. The
CSVs are averages over runs and name no TREC run.

## Verdicts

```bash
julia --project=. scripts/power/judge.jl \
    --measures OUTPUT/measures.csv --comparisons OUTPUT/comparisons.csv \
    --margin 3 --power 0.1 --ceiling 0.95 --max-step 0.15
```

Applies the plan's rules to any-pair and per-pair power over all pairs,
on the steps above 0 up to `--max-step`:

- a comparison counts where either power exceeds `--power`, and is left
  out where both exceed `--ceiling`;
- it is below, level or above by `--margin` Monte Carlo errors of the
  difference;
- per measure, competitor and cell size, the verdict is overturned if
  two adjacent steps are above, holds if no two adjacent steps are level
  or above, is mixed otherwise, and is not judged if no step counted.
  A single step cannot decide a verdict, so isolated steps above, not
  adjacent, leave it holding; the counts of each class are given with
  it.

The verdicts go to standard output as CSV. Standard error gives their
tally, and question 1's second part: whether the randomized Tukey HSD's
per-pair power at 5 and 10 systems exceeds `--power` by the margin at two
adjacent steps.
