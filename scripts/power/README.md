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
top of the script, then `near-zero.jl`. It writes to OUTPUT
`measures.csv`, `comparisons.csv`, `verdicts.csv` and `near-zero.csv`,
`log` (what the scripts report on standard error) and `run.json`, a
record of the run as the replication runner makes one: start and end,
commit, Julia version and threads, the runs, and the plan's values.

With `-c`, it first runs `thresholds.jl` on CALIBRATION at the plan's
level (0.05) and floor (0.04) and writes `thresholds.csv`; measures at
those thresholds instead of alpha; runs `bootstrap.jl` with the plan's
200 resamples and seed 5 and writes `bootstrap.csv` and
`covariance.csv`; judges with the thresholds' uncertainty added to the
errors; and runs `check-calibration.jl` in place of `near-zero.jl`,
writing `calibration-check.csv`.

The analysis of run A at alpha is `results/power/alpha`, from
`-r results/reduced/20261229-005225`; the analysis at equal achieved
error (#39) is `results/power/calibrated`, from
`-r results/reduced/20261229-005225 -c results/reduced/20261229-050235`.

## The Power module

Each script is a command-line wrapper around [Power.jl](Power.jl), a
module that holds the types and methods they share:

- [procedures.jl](procedures.jl): the authors' twelve procedures, in the
  order of their per-run files (the t-test and the Wilcoxon test
  unadjusted and with Bonferroni, Holm, Benjamini-Hochberg and
  Benjamini-Yekutieli, the randomized Tukey HSD, and ANOVA with Tukey),
  each turning a simulation's raw p-values into adjusted p-values with
  MultipleTesting.jl; and the four competitors.
- [cells.jl](cells.jl): `Cell`, a cell size: the metric, the numbers of
  systems and of topics. Every table keys its lines by the cell's
  three columns, so a run with two metrics keeps them apart.
- [records.jl](records.jl): `Simulations`, one record file read once,
  with its cell size and step, the pairs' distances, each procedure's
  adjusted p-values (a row per pair, a column per simulation) and the
  authors' recorded decisions; `load(Simulations, run, file)`.
- [limits.jl](limits.jl): the thresholds a procedure rejects at,
  `Alpha` (every procedure at one level) or `Calibrated` (each its own,
  from `thresholds.csv`, with its status), and `limit(t, cell, test)`
  for each. A script's `--alpha` or `--thresholds` picks one.
- [rejections.jl](rejections.jl): power at a threshold, in one place.
  `rejected(s, test, t)` is a procedure's rejections in a file's
  simulations: a pair is rejected when its adjusted p-value is at most
  the threshold. `per_simulation` turns them into a measure per
  simulation: at least one pair rejected (`fwer` at step 0, `any`
  above it), every pair (`complete`), or the share of pairs
  (`per_pair`).
- [calibration.jl](calibration.jl): `Calibration`, a run's smallest
  adjusted p-value per simulation and procedure at step 0, by cell
  size, the cell sizes in order; `load(Calibration, run)`; and the
  plan's rule for a threshold, `threshold_table`.
- [errors.jl](errors.jl): the errors a comparison is judged by,
  `Paired` (the paired Monte Carlo error alone) or `Bootstrapped` (with
  the calibrated thresholds' uncertainty); the judge's `--bootstrap`
  and `--covariance` pick one.
- [rules.jl](rules.jl): the plan's rules for judging, `Rules`, and
  which steps are judged.

## Thresholds

```bash
julia --project=. --threads=auto scripts/power/thresholds.jl \
    --run CALIBRATION --level 0.05 --floor 0.04 --output thresholds.csv
```

Loads CALIBRATION (run B) as a `Calibration`: for each cell size and
procedure, the smallest adjusted p-value of each simulation at step 0,
since the procedure rejects some pair at threshold `t` exactly when it
is at most `t`. The threshold is the largest of these observed values
at which the share of simulations rejecting, the FWER, is at most
`--level` (README section 8, "The calibration"); taking it at an
observed value, not at a quantile, keeps tied p-values together. One
line per cell size and procedure, the cell sizes in order, gives the
threshold, the FWER it achieves with its Monte Carlo error, and a
status:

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

Loads every record file of RUN as `Simulations`, one file per thread,
measures every procedure in every simulation, averages the
per-simulation values with DataFrames, and writes two CSVs to OUTPUT:

- `measures.csv`: one line per cell size, step, procedure and measure,
  with the number of simulations, the mean and its Monte Carlo error
  (the standard deviation over simulations over the square root of
  their number). The measures are the FWER at step 0 (`fwer`) and, at
  the other steps, complete power (`complete`), any-pair power (`any`)
  and per-pair power (`per_pair`), overall and, with `distance`, over
  the pairs whose systems' shift multipliers differ by that much.
- `comparisons.csv`: for each of the four competitors (the t-test and
  Wilcoxon with Holm, Wilcoxon with BH, the t-test with Bonferroni), the
  randomized Tukey HSD's mean (`tukey`), the competitor's (`other`),
  and their difference with the Monte Carlo error of the per-simulation
  difference, which allows for their being computed on the same
  simulations.

At alpha it checks the adjusted p-values against the authors' recorded
decisions, for every procedure but the randomized Tukey HSD, whose
p-values here are the library's, and exits with 1 if any differs; at
calibrated thresholds there is nothing to check, since the authors
decided at alpha. The CSVs are averages over runs and name no TREC run.

## The thresholds' uncertainty

```bash
julia --project=. --threads=auto scripts/power/bootstrap.jl \
    --run RUN --calibration CALIBRATION --level 0.05 --floor 0.04 \
    --resamples 200 --seed 5 --output bootstrap.csv \
    --covariance covariance.csv
```

The plan adds the calibrated thresholds' own uncertainty to the errors
of the comparisons at those thresholds, by a bootstrap of CALIBRATION
(README section 8, "The calibration"). The script loads CALIBRATION as
a `Calibration` for the randomized Tukey HSD and its four competitors.
Each resample draws its simulations with replacement within each cell
size, all procedures together, seeded by `--seed` and drawn cell size
by cell size in order; a resample is itself a `Calibration`, and its
thresholds come from `threshold_table`, the rule `thresholds.jl` uses
(one not calibratable in a resample rejects nothing there).

For each record file of RUN above step 0, it then takes each
procedure's mean any-pair and per-pair power, by `rejected` and
`per_simulation` as `measures.jl` does, at the thresholds from all of
CALIBRATION and at each resample's, and writes, for every comparison,
the difference at the full-sample thresholds, which must be the one in
`comparisons.csv`, and the variance of the difference over the
resamples. To `--covariance` it writes, for each comparison and every
two of its steps (the smaller first), the covariance of the two steps'
differences over the resamples: the steps of a cell size share each
resample's thresholds, so their bootstrap errors are not independent.
These are summaries of the resamples, which are not kept: the same seed
gives them again. Standard error gives how often a procedure was not
calibratable in a resample.

## Verdicts

```bash
julia --project=. scripts/power/judge.jl \
    --comparisons OUTPUT/comparisons.csv \
    --margin 3 --power 0.1 --ceiling 0.95 --max-step 0.15 \
    {--alpha 0.05 | --thresholds thresholds.csv} \
    [--bootstrap bootstrap.csv --covariance covariance.csv]
```

Applies the plan's rules to any-pair and per-pair power over all pairs,
on the steps above 0 up to `--max-step`:

- a comparison counts where either power exceeds `--power`, and is left
  out where both exceed `--ceiling`;
- it is below, level or above by `--margin` errors of the difference;
- per measure, competitor and cell size, the verdict is overturned if
  two adjacent steps are above, holds if no two adjacent steps are level
  or above, is mixed otherwise, and is not judged if no step counted.
  A single step cannot decide a verdict, so isolated steps above, not
  adjacent, leave it holding; the counts of each class are given with
  it.

Each verdict comes with the average difference over the counted steps
and its error, a descriptive summary that decides nothing. The verdicts
go to standard output as CSV; standard error gives their tally.

`--alpha` or `--thresholds` says where the comparisons were measured.
At calibrated thresholds the calibration's rules apply: where the
randomized Tukey HSD or the competitor is not calibratable in a cell
size, the verdict is `not calibratable`; where either is below the
floor, it is `below floor`, its counts reported but deciding nothing.

Without `--bootstrap` and `--covariance`, a comparison's error is its
paired Monte Carlo error, and the average's error the square root of
the sum of the steps' squared errors over their number. With them (both
or neither), each step's error is the root sum of squares of its paired
error and the bootstrap's standard deviation, and the average's error
adds the bootstrap's variances and covariances over every pair of
counted steps (README section 8). The judge stops if a judged
comparison has no bootstrap, or if the bootstrap's difference differs
from the comparison's by more than 1e-12, since then the two were made
at different thresholds.

## The calibration's check

```bash
julia --project=. scripts/power/check-calibration.jl \
    --measures OUTPUT/measures.csv --thresholds thresholds.csv \
    --margin 3
```

The plan's check of the calibration: each calibrated procedure's FWER
at its threshold in the measured run, against the FWER it achieved in
the calibration run, within the margin times both runs' errors. The
table goes to standard output as CSV; standard error gives the tally
and each failure. A failure is reported and does not stop the analysis.

## Question 1's second part

```bash
julia --project=. scripts/power/near-zero.jl \
    --measures OUTPUT/measures.csv --margin 3 --power 0.1 --max-step 0.15
```

From the measures at alpha: at 5 and 10 systems, whether the randomized
Tukey HSD's per-pair power exceeds `--power` by the margin at two
adjacent steps, in which case the paper's "virtually no power" does not
hold of it. The table goes to standard output as CSV, one line per cell
size in order; standard error gives each answer.

## Figures

```bash
julia --project=. scripts/power/plot.jl \
    --measures OUTPUT/measures.csv --metric MAP --measure per_pair \
    --max-step 0.15 --figure per_pair.png
```

Draws one measure (`any`, `per_pair` or `complete`, over all pairs) of
one metric against the effect step, up to `--max-step`, for the
randomized Tukey HSD and its four competitors, in the paper's grid of
systems by topics.
