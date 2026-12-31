# Power at alpha and at equal achieved error

The analyses of issues #39 and #40, by the plan in README section 8,
"Power at equal achieved error and per pair", from a run made with
records and the library's randomized Tukey HSD p-values
([../reduced/README.md](../reduced/README.md), "The runs for #39 and
#40").

## Running it

```bash
scripts/power/run.sh -r RUN [-c CALIBRATION] -o OUTPUT
```

Runs `measures.jl` at alpha 0.05, then `judge.jl` with the plan's margin
(3), power floor (0.1), ceiling (0.95) and last step (0.15), set at the
top of the script, writing to OUTPUT the three CSVs, `log` (what the
scripts report on standard error) and `run.json`, a record of the run as
the replication runner makes one: start and end, commit, Julia version
and threads, the runs, and the plan's values. With `-c`, it
first runs `thresholds.jl` on CALIBRATION at the plan's level (0.05) and
floor (0.04), writes `thresholds.csv` to OUTPUT, and measures and judges
at those thresholds instead of alpha; after measuring, it runs
`bootstrap.jl` with the plan's 200 resamples and seed 5, writes
`bootstrap.csv` and `covariance.csv`, and judges with the thresholds'
uncertainty added to the errors.

The analysis of run A at alpha is `results/power/alpha`, from
`-r results/reduced/20261229-005225`; the analysis at equal achieved
error (#39) is `results/power/calibrated`, from
`-r results/reduced/20261229-005225 -c results/reduced/20261229-050235`.

## The procedures

[procedures.jl](procedures.jl), included by the scripts, lists the
authors' twelve procedures in the order of their per-run files: the
t-test and the Wilcoxon test unadjusted and with Bonferroni, Holm,
Benjamini-Hochberg and Benjamini-Yekutieli, the randomized Tukey HSD,
and ANOVA with Tukey. It turns each simulation's raw p-values into
adjusted p-values, with MultipleTesting.jl, so that a procedure at
threshold `t` rejects the pairs whose adjusted p-value is at most `t`:
at `t` = alpha the authors' decision, at another `t` the same procedure
at level `t`. It also lists the four competitors. [records.jl](records.jl),
also included, reads a run's record files with their `tukey/`
counterparts, and [calibration.jl](calibration.jl) a run's smallest
adjusted p-values at step 0 and the plan's rule for a threshold.

## Thresholds

```bash
julia --project=. --threads=auto scripts/power/thresholds.jl \
    --run CALIBRATION --level 0.05 --floor 0.04 --output thresholds.csv
```

Reads the simulations at step 0 of CALIBRATION (run B) and, for each
cell size and procedure, takes the smallest adjusted p-value of each
simulation: the procedure rejects some pair at threshold `t` exactly
when it is at most `t`. The threshold is the largest of these observed
values at which the share of simulations rejecting, the FWER, is at
most `--level` (README section 8, "The calibration"); taking it at an
observed value, not at a quantile, keeps tied p-values together. One
line per cell size and procedure gives the threshold, the FWER it
achieves with its Monte Carlo error, and a status:

- `calibrated`;
- `below floor`: the achieved FWER is under `--floor`, so the
  procedure is not at equal achieved error;
- `not calibratable`: even the smallest observed value gives an FWER
  above `--level`; the threshold is empty and the procedure rejects
  nothing.

Standard error gives the tally and each procedure that is not
calibrated.

## Measures

```bash
julia --project=. --threads=auto scripts/power/measures.jl \
    --run RUN --alpha 0.05 --output OUTPUT
julia --project=. --threads=auto scripts/power/measures.jl \
    --run RUN --thresholds thresholds.csv --output OUTPUT
```

With `--alpha`, every procedure rejects at alpha; with `--thresholds`,
each at its own threshold in each cell size, from `thresholds.jl`. One
of the two is required.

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
check is made at alpha only, where the authors' decisions were made.
The CSVs are averages over runs and name no TREC run.

## The thresholds' uncertainty

```bash
julia --project=. --threads=auto scripts/power/bootstrap.jl \
    --run RUN --calibration CALIBRATION --level 0.05 \
    --resamples 200 --seed 5 --output bootstrap.csv \
    --covariance covariance.csv
```

The plan adds the calibrated thresholds' own uncertainty to the errors
of the comparisons at those thresholds, by a bootstrap of CALIBRATION
(README section 8, "The calibration"). The script reads both runs once.
For each record file of RUN at a step above 0, and for the randomized
Tukey HSD and its four competitors, it keeps the adjusted p-values over
all simulations and pairs, and each simulation's smallest, both sorted:
at a threshold, any-pair power is the share of smallest values at most
the threshold, and per-pair power the share of all values, since every
simulation of a file has the same pairs; each is a binary search.

It then draws `--resamples` resamples of CALIBRATION's simulations
within each cell size, with replacement, seeded by `--seed` and drawn
cell size by cell size in sorted order; recomputes each procedure's
threshold in each, as `thresholds.jl` does (one not calibratable in a
resample rejects nothing there); and writes, for every comparison of
any-pair and per-pair power, the difference at the thresholds from all
of CALIBRATION, which must be the one in `comparisons.csv`, and the
variance of the difference over the resamples. To `--covariance` it
writes, for each comparison and every two of its steps (the smaller
first), the covariance of the two steps' differences over the
resamples: the steps of a cell size share each resample's thresholds,
so their bootstrap errors are not independent. These are summaries of
the resamples, which are not kept: the same seed gives them again.
Standard error gives how often a procedure was not calibratable in a
resample.

## Verdicts

```bash
julia --project=. scripts/power/judge.jl \
    --measures OUTPUT/measures.csv --comparisons OUTPUT/comparisons.csv \
    --margin 3 --power 0.1 --ceiling 0.95 --max-step 0.15 \
    [--thresholds thresholds.csv] \
    [--bootstrap bootstrap.csv --covariance covariance.csv]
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

With `--thresholds`, the measures having been made at those thresholds,
the calibration's rules apply: where the randomized Tukey HSD or the
competitor is not calibratable in a cell size, the verdict is `not
calibratable`; where either is below the floor, it is `below floor`,
its counts reported but deciding nothing. Standard error then also
gives the plan's check of the calibration: each procedure's FWER at its
threshold in the judged run against the FWER it achieved in the
calibration run, within the margin times both runs' errors, with each
failure. A failure is reported and does not stop the analysis.

With `--bootstrap`, each comparison's error is, before it is
classified, the root sum of squares of its paired error and the
bootstrap's standard deviation. The judge stops if a judged comparison
has no bootstrap, or if the bootstrap's difference differs from the
comparison's by more than 1e-12, since then the two were made at
different thresholds. `--covariance` must come with it: the average
difference's error is then the square root of the counted steps'
squared paired errors plus the bootstrap's variances and covariances
over every pair of counted steps, over their number (README section
8).
Question 1's second part is reported too but belongs to alpha.
