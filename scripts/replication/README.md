# Averages over runs

```bash
julia --project=. --threads=auto scripts/replication/average.jl \
    --run results/reduced/20261226-152647 \
    > results/replication/averages.csv
```

Averages the per-run output of one run of
[../reduced/run.sh](../reduced/run.sh) over the TREC runs, as the
authors' plotting scripts do (README section 8, "What counts as a
replication"). The run folder is in the private submodule at
`results/reduced`; the averages name no TREC run, so they are
committed to this repository (`CONTRIBUTING.md`, "Output whose data may
not be published is kept private").

`--run` is the folder of one run: the `logreg_*` folders in it are read,
one per metric, number of systems and number of topics, with one file
per TREC run and effect step. The metric, alpha, the cell size and `S`
are taken from the folder names. The files are read by one `CSV.File`
call on the list of them, which parses them in parallel, one task per
file, on all the threads Julia is started with (`--threads=auto` uses
every core), and labels each row with its file. The rates are then put
in a table of one row per file and test, grouped and averaged with
DataFrames.

The output, on standard output, is one CSV line per metric, alpha,
number of systems, number of topics, effect step and test:

- `runs`: the number of TREC runs averaged;
- `simulations`: the simulations per run, `S`, from the folder name;
- `n`: `runs * simulations`, the simulations behind the average;
- `mean`: the average of the per-run rates. With the same `S` for every
  run, it is also the fraction of all `n` simulations in which the test
  rejected: at step 0 any null hypothesis (an error), at other steps all
  of them (complete power) [verified: read, `computeMetric` in
  `SystemModel.java` at `e6bcc5c`];
- `mc_error`: the Monte Carlo error `sqrt(mean * (1 - mean) / n)`.

A summary goes to standard error. The script stops, naming the file,
if a file is not a header and one line of rates or lists other tests
than the rest; it stops if a rate is not a number; and it stops if the
averages do not all rest on the same number of runs, which is how a
missing file shows.

# Judging the claims

```bash
julia --project=. scripts/replication/judge.jl \
    --averages results/replication/averages.csv \
    --margin 3 --max-step 0.15 --power 0.1 --gap 0.1
```

Applies the five claims of README section 8, "What counts as a
replication", to the averages, by the rules in "How each claim is
decided" there; the options are the values the claims name. Claims 1
and 2 are judged at step 0, claims 3 to 5 on the steps above 0 up to
`--max-step`.

The output, on standard output, is one CSV line per check of a claim in
a cell: the claim, the number of systems and topics, the step, what is
compared (`subject`), the difference found (`value`), the margin it is
held to (`bound`, the margin times the Monte Carlo error), whether the
claim holds there, and, for claim 3, whether it is reversed. Each claim
reads `value` against `bound` its own way:

1. `value` is the randomized Tukey HSD's FWER minus alpha; holds if its
   size is at most `bound`.
2. `value` is how far the rate is on the claimed side of alpha; holds if
   it is more than `bound`.
3. `value` is the randomized Tukey HSD's power minus the other test's,
   checked where either exceeds `--power`; holds if at most `bound`. The
   last line, the gap at 3 systems, 50 topics and the largest step, holds
   if `--gap` minus the gap is at most `bound`.
4. `value` is the power minus `--power`; holds if at most `bound`.
5. `value` is the power at 10 topics minus that at 50; holds if at most
   `bound`.

The number of checks, how many failed, and the verdict go to standard
error.

# Figures

```bash
julia --project=. scripts/replication/plot.jl \
    --averages results/replication/averages.csv \
    --max-step 0.15 --margin 3 --fwer-max 0.10 \
    --figure1 results/replication/figure1.png \
    --figure2 results/replication/figure2.png
```

Draws the replication's versions of Figures 1 and 2 of the paper with
CairoMakie, laid out as the paper lays them out: a grid of 3, 5 and 10
systems down and 10, 30 and 50 topics across, with the tests labelled
as the authors' plotting scripts label them. The extension of each
output file sets its format (`.png`, `.pdf`, `.svg`).

- Figure 1: the FWER of each test at step 0, with error bars of
  `--margin` Monte Carlo errors either side, and alpha as a dotted line.
  The axis stops at `--fwer-max`, which the paper sets to 0.10 with
  ticks every 0.02 and at alpha [verified: read,
  `plot-simulation-fwer.py` at `e6bcc5c`]. A taller bar, as the
  unadjusted tests' are, is cut there without its error bar, and its
  value is written on it.
- Figure 2: the complete power of each test against the effect step, up
  to `--max-step`. Colour marks the correction, line style the test.

Figure 2 leaves out the unadjusted t-test and Wilcoxon, and says so
under the grid: their complete power equals that of the same test with
Benjamini-Hochberg at every step, so their curves would lie under those
[verified: equal in `averages.csv`]. Both reject every hypothesis
exactly when the largest p-value is at most alpha [reasoned]. The
script checks the equality and stops if it does not hold.

# Past the plotted steps

```bash
julia --project=. scripts/replication/beyond.jl \
    --averages results/replication/averages.csv \
    --margin 3 --min-step 0.155 --power 0.1 \
    > results/replication/beyond.csv
```

Answers the three questions of issue #29, fixed there before any average
was computed, on the effect steps from `--min-step` up, past the 0.15
that Figure 2 shows. They are findings, not part of the verdict of
README section 8.

1. Claim 3's ordering: where either power exceeds `--power`, is the
   randomized Tukey HSD's complete power above that of Wilcoxon with BH
   or the t-test with Bonferroni by more than `--margin` errors of the
   difference?
2. Claim 4: at 5 and 10 systems, is the randomized Tukey HSD's complete
   power above `--power` by more than `--margin` errors at `--power`?
3. Monotone curves: for each test and cell size, does complete power
   fall from one step to the next by more than `--margin` errors of the
   difference? Pairs of steps are taken within the range checked.

The output, on standard output, is one CSV line per check, with the
same columns as `judge.jl`'s but `question` for `claim` and no
`reversed`; `step` is the later step of a pair in question 3. The count
of checks and failures per question goes to standard error.
