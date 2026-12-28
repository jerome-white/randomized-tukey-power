# Reduced simulation run

```bash
./run.sh -r RUNS -q QRELS [-j JOBS] [-s SEED]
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
- JOBS (`-j`) is the number of containers run at once; see "Running in
  parallel" below.
- SEED (`-s`) is the base seed of the simulations. Each simulation's own
  generator is seeded from it and the simulation's metric, alpha, cell
  size, run, effect step and number, so a seeded run gives the same
  output whatever the number of containers or threads. Without it the
  simulations are unseeded, as in the authors' code.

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
  image, Java version, the grid, the number of containers (`jobs`) and
  of CPUs Docker reported (`cpus`), the base seed (`seed`, a string, or
  null when unseeded), the qrels' SHA-256, the run files
  used (`runs`), and the end time (`end`), which a run that fails or is
  stopped never writes;
- `log.N`: the authors' own log from container N, with its timestamps;
- `logreg_*`: their output, one folder per metric, number of systems and
  number of topics, one file per run and effect step.

The grid in the script is the one fixed in README section 8, "What
counts as a replication": average precision; 3, 5 and 10 systems; 10, 30
and 50 topics; all 51 effect steps; 16 simulations per run. That run was
unseeded, so its committed folder is its only record; a seeded run can
be made again.

`results/reduced` is a submodule: a private repository, because the
per-run files name TREC runs (README section 8, "The replication
data"). A run's folder is committed there, then the new submodule
pointer here. Without access to it, the folder is empty after a clone
and the runner still writes into it; its output then stays local.

## Running in parallel

The authors' code works through the grid one cell size at a time, then
one run at a time, then one effect step at a time. For each run and step
it runs the S simulations on a pool of threads, one per CPU, waits for
all of them, and writes one result file [verified: read,
`ExperimentCompareTests.java` and `SystemModel.java` at `e6bcc5c`]. So
one process never uses more than S cores, and when S is not a multiple
of the CPU count some cores wait for the last simulations of each batch.

The script therefore starts JOBS containers of the same image, all
writing to the same output folder. Before computing a result, the
authors' code claims it with a placeholder file (`.tmp`), created only
if it does not exist, and skips any result already claimed or written
[verified: read, same file]. So the containers share out the results
between them and none is computed twice. Each container fits each run's
curves before it looks for work, so the fits are repeated JOBS times;
they are done once per run and cell size, not per step.

Without `-j`, JOBS is set from the CPUs Docker reports, so that the
containers offer about twice as many threads as there are cores:
`ceil(2 * CPUs / S)`. With S = 16 that is 2 containers on 10 or 12 CPUs
and 8 on 64. The setting changes only how long a run takes, not its
results. On a Mac the CPUs Docker can use are set in Docker Desktop
(Settings, Resources), outside this script.

A stopped run (Ctrl-C) stops its containers and leaves a folder with no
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
