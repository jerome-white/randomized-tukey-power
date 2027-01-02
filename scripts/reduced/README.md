# Reduced simulation run

```bash
./run.sh -r RUNS -q QRELS [-n S] [-m METRICS] [-y SYSTEMS] [-t TOPICS]
         [-e STEP] [-b BOUND] [-s SEED] [-S SHIFTS ...] [-R] [-T]
```

Runs the authors' simulation experiment at a reduced scale (issue #18):
the data behind the replication of Figures 1 and 2 of the paper (README
section 8, "What counts as a replication"). It is run from anywhere
inside the repository; "From a fresh clone" below lists what it needs
and the steps from the start.

- RUNS (`-r`) is the directory of gzipped TREC-8 run files fetched by
  [../trec8/fetch-runs.sh](../trec8/fetch-runs.sh). This script does not
  check them: run `fetch-runs.sh` on the directory first, which checks
  it against the recorded checksums and fetches nothing if it passes.
- QRELS (`-q`) is the qrels file written by
  [../trec8/fetch-qrels.sh](../trec8/fetch-qrels.sh).
- The grid: S (`-n`) simulations per run; METRICS (`-m`), SYSTEMS (`-y`)
  and TOPICS (`-t`), comma-separated; the effect STEP (`-e`), with steps
  run from 0 while at most BOUND (`-b`). Their defaults, at the top of the
  script, are the replication's grid (below); `-h` shows them.
- SEED (`-s`) is the base seed of the simulations. Each simulation's own
  generator is seeded from it and the simulation's metric, alpha, cell
  size, run, effect step and number, so a seeded run gives the same
  output whatever the number of threads. Without it the
  simulations are unseeded, as in the authors' code.
- SHIFTS (`-S`, once per number of systems) are shift multipliers,
  comma-separated, for the number of systems that is their length: for
  example `-S 0,0,1 -S -2,-1,0,0,1` for 3 and 5 systems. A system with
  multiplier i has the run's curves with weights scaled by 1 + i times
  the effect step, so equal multipliers give equal systems (issue #59).
  A number of systems without a list keeps the authors' equal spacing,
  the consecutive integers around 0; two lists of one length, or a list
  for a number the grid does not run, stop the run. The fork takes the
  lists as one property, `-Dshifts=0,0,1;-2,-1,0,0,1`, since Java keeps
  one value per property name. In the records a system is named by its
  multiplier, and a multiplier that repeats gets a copy number from its
  second occurrence on (`0`, `0#2`).
- `-R` asks for a record of every simulation; see "Records" below.
- `-T` skips the authors' randomized Tukey HSD: the per-run files hold
  NaN for it, and the records null. Its p-values then come from
  RandomizedTukeyHSD.jl, computed from the records by
  [../records/tukey.jl](../records/tukey.jl) (issue #56).

All 129 runs named in
[data/trec8/run-urls.txt](../../data/trec8/run-urls.txt) are used, as
the rule on issue #18 requires.

The runs stay on the maintainer's machine (README section 8, "The
replication data"): they are unzipped to a temporary
directory, which is all the container sees. The authors' parser reads
plain text only, and their plotting scripts take the unzipped names,
`input.RUNID`.

The script builds the image of the authors' code
([../../docker/otero](../../docker/otero)), from our fork of it, whose
grid is set by the values at the top of the script, and runs their
simulation experiment. Each run writes a new folder,
`results/reduced/YYYYMMDD-HHMMSS`, holding:

- `run.json`: the record of the run: start time (`start`), commit,
  image, Java version, the grid (with `shifts`, the lists given with
  `-S`, empty without), the number of CPUs Docker reported
  (`cpus`) and, in runs made with several containers, their number
  (`jobs`), the base seed (`seed`, a string, or null when unseeded),
  whether records were asked for (`records`) and their significant
  digits (`record_digits`), whether the authors' randomized Tukey HSD
  ran (`tukey`), the qrels' SHA-256, the run files used (`runs`), and
  the end time (`end`), which a run that fails or is stopped never
  writes;
- `log`: the authors' own log, with its timestamps (`log.N`, one per
  container, in runs made with several containers);
- `logreg_*`: their output, one folder per metric, number of systems and
  number of topics, one file per run and effect step;
- `records/`, with `-R`: a record of every simulation; see "Records".

The grid's defaults are the replication's, fixed in README section 8,
"What counts as a replication": average precision; 3, 5 and 10 systems;
10, 30 and 50 topics; all 51 effect steps; 16 simulations per run. That
run was unseeded, so its committed folder is its only record; a seeded
run can be made again.

`results/reduced` is a submodule: a private repository, because the
per-run files name TREC runs (README section 8, "The replication
data"). A run's folder is committed there, then the new submodule
pointer here. Without access to it, the folder is empty after a clone
and the runner still writes into it; its output then stays local.

## The runs for #39 and #40

The plan in README section 8, "Power at equal achieved error and per
pair", fixes two runs (issue #48), each followed by the randomized
Tukey HSD's p-values from the library and the check of its records.
From the top of the repository, with the runs and qrels fetched as in
"From a fresh clone":

```bash
# Run A, for power: steps 0 to 0.15, 16 simulations per run.
./scripts/reduced/run.sh -r tmp/data -q tmp/qrels/qrels.trec8.adhoc \
    -n 16 -b 0.155 -s 1 -R -T
# Run B, for the thresholds: step 0 only, 128 simulations per run.
./scripts/reduced/run.sh -r tmp/data -q tmp/qrels/qrels.trec8.adhoc \
    -n 128 -b 0 -s 3 -R -T
```

then, for each run's folder RUN,

```bash
julia --project=. --threads=auto scripts/records/tukey.jl \
    --run RUN --trials 100000 --seed SEED
julia --project=. scripts/records/check.jl --run RUN
```

with SEED 2 for run A and 4 for run B. The seeds are arbitrary, and
fixed here before the runs. A bound of 0.155 runs the steps to 0.15,
since the authors' loop adds the step repeatedly and overshoots 0.15
(issue #18).

## The runs for #41

The plan in README section 8, "Error control under mixed nulls", fixes
four runs (issue #82), one per arrangement of equal and different
systems, set with `-S` (#59), at 64 simulations per run and steps 0 to
0.15 by 0.03, each followed, as for runs A and B, by the library's
p-values and the check of its records:

```bash
# Run C: an equal pair at the bottom of the spread.
./scripts/reduced/run.sh -r tmp/data -q tmp/qrels/qrels.trec8.adhoc \
    -n 64 -e 0.03 -b 0.155 -s 6 -R -T \
    -S 0,0,1 -S -2,-2,-1,0,1 -S -4,-4,-3,-2,-1,0,1,2,3,4
# Run D: an equal pair at the top of the spread.
./scripts/reduced/run.sh -r tmp/data -q tmp/qrels/qrels.trec8.adhoc \
    -n 64 -e 0.03 -b 0.155 -s 8 -R -T \
    -S 0,1,1 -S -2,-1,0,1,1 -S -4,-3,-2,-1,0,1,2,3,4,4
# Run E: a block of equal systems at 0, 5 and 10 systems only.
./scripts/reduced/run.sh -r tmp/data -q tmp/qrels/qrels.trec8.adhoc \
    -n 64 -y 5,10 -e 0.03 -b 0.155 -s 10 -R -T \
    -S 0,0,0,1,2 -S 0,0,0,0,0,1,2,3,4,5
# Run F: two equal blocks one step apart, 5 and 10 systems only.
./scripts/reduced/run.sh -r tmp/data -q tmp/qrels/qrels.trec8.adhoc \
    -n 64 -y 5,10 -e 0.03 -b 0.155 -s 12 -R -T \
    -S 0,0,1,1,1 -S 0,0,0,0,0,1,1,1,1,1
```

then, for each run's folder RUN,

```bash
julia --project=. --threads=auto scripts/records/tukey.jl \
    --run RUN --trials 100000 --seed SEED
julia --project=. scripts/records/check.jl --run RUN
```

with SEED 7 for run C, 9 for D, 11 for E and 13 for F. A bound of
0.155 runs the steps to 0.15, the sixth step, 0.18, being past it.
The authors' per-run rates in these runs count every pair as different
at any step above 0, so they are not the measures of the plan; the
check still holds them to the records.

## Records

With `-R`, the fork writes a record of every simulation (its issue #5;
issue #58 here), for analyses that need more than the authors' rates:
one gzipped JSON Lines file per metric, cell size and step,

    records/<metric>/systems-<m>/topics-<n>/step-<es>.jsonl.gz

with one line per run and simulation, a JSON object that describes
itself:

- `metric`, `alpha`, `step`, `run`, `simulation`, `seed`;
- `topics`: the topic ids, in the order of each system's scores;
- `scores`: each system's scores, keyed by its shift multiplier `i` (its
  curves scaled by `1 + i * step`); a multiplier that repeats (`-S`)
  gets a copy number from its second occurrence on, `0#2`, so the part
  of a key before `#` is always the multiplier;
- `pvalues`: the raw p-value of every pair, keyed `"a,b"` by the two
  systems' keys, for the t-test (`ttest`), the Wilcoxon test
  (`wilcoxon`), ANOVA with Tukey (`anova`) and the randomized Tukey HSD
  (`tukey`); a test that was not computed is null;
- `authors`: the 0 or 1 the authors' code computed for each of its twelve
  tests, whose averages over a run's simulations are its per-run rates.

Scores and p-values are rounded to `record_digits` significant digits
(8, set at the top of the script). The folders only split the output
into files of a manageable size. `scripts/records/check.jl` checks a run's
records against its per-run files.

## Running in parallel

One container runs the simulation, on every CPU Docker gives it. The
authors' code ran each run and step as a batch of S simulations and
waited for the batch before the next, so every batch ended with threads
idle [verified: read, `ExperimentCompareTests.java` and `SystemModel.java`
at `e6bcc5c`]; the reduced run of `20261226-152647` worked around it with
two containers sharing the output folder. Our fork now puts every
simulation of a cell size on one queue (randomized-tukey-power-reference,
issue #4; issue #55 here), so one container keeps every thread busy, and
its output for a seed is the same as before. The CPUs Docker can use are
set, on a Mac, in Docker Desktop (Settings, Resources), outside this
script; they change how long a run takes, not its results.

A stopped run (Ctrl-C) stops its container and leaves a folder with no
`end`, and with `.tmp` placeholders for the results that were under way.
It is not resumed: run the script again, into a new folder.

## From a fresh clone

Needs:

- Docker. On a Mac, Docker Desktop, with as many CPUs as the machine
  has (Settings, Resources).
- jq and wget.
- GNU coreutils, ahead of the system's own tools on the `PATH`. The
  scripts use GNU options that macOS's tools do not have (`date --utc`,
  `mktemp --directory`, `head --lines`, `cut --delimiter`), and
  `sha256sum` and `realpath`.
- A NIST login for the TREC-8 runs (README section 8, "The replication
  data").

From the top of the repository, with USER the NIST login's username:

```bash
git submodule update --init docker/otero/reference
./scripts/trec8/fetch-runs.sh -u USER -o tmp/data
./scripts/trec8/fetch-qrels.sh -o tmp/qrels
./scripts/reduced/run.sh -r tmp/data -q tmp/qrels/qrels.trec8.adhoc
```

The first fetches the authors' code, from our fork of it, which the
Docker image is built from (`docker/otero/Dockerfile`). The second asks
for the password and fetches the 129 runs one at a time, with a pause
between them; if `tmp/data` already holds them and they pass the
checksum test, it fetches nothing. The third fetches and checks the
qrels. The fourth runs the experiment and prints the folder it writes
to. Any directories will do in place of `tmp/data` and `tmp/qrels`;
neither is tracked by git.

Progress can be followed by counting the result files, of which a full
run writes one per run and cell (129 * 459 = 59,211 for the grid in
README section 8):

```bash
find results/reduced/YYYYMMDD-HHMMSS -name '*.tsv' | wc -l
```
