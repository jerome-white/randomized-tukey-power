# Reduced simulation run

```bash
./run.sh -r RUNS -q QRELS [-j JOBS]
```

Runs the authors' simulation experiment at a reduced scale (issue #18):
the data behind the replication of Figures 1 and 2 of the paper (README
section 8, "What counts as a replication"). Needs Docker and jq, and is
run from anywhere inside the repository.

- RUNS (`-r`) is the directory of gzipped TREC-8 run files fetched by
  [../trec8/fetch-runs.sh](../trec8/fetch-runs.sh). This script does not
  check them: run `fetch-runs.sh` on the directory first, which checks
  it against the recorded checksums and fetches nothing if it passes.
- QRELS (`-q`) is the qrels file written by
  [../trec8/fetch-qrels.sh](../trec8/fetch-qrels.sh).
- JOBS (`-j`) is the number of containers run at once; see "Running in
  parallel" below.

All 129 runs named in
[data/trec8/run-urls.txt](../../data/trec8/run-urls.txt) are used, as
the rule on issue #18 requires.

The runs stay on the maintainer's machine (README section 8, "The
replication data"): they are unzipped to a temporary
directory, which is all the container sees. The authors' parser reads
plain text only, and their plotting scripts take the unzipped names,
`input.RUNID`.

The script builds the image of the authors' code
([../../docker/otero](../../docker/otero)), patched so that its grid is
set by the values at the top of the script
([grid.patch](../../docker/otero/grid.patch)), and runs their simulation
experiment. Each run writes a new folder,
`results/reduced/YYYYMMDD-HHMMSS`, holding:

- `run.json`: the record of the run: start time (`start`), commit,
  image, Java version, the grid, the number of containers (`jobs`) and
  of CPUs Docker reported (`cpus`), the qrels' SHA-256, the run files
  used (`runs`), and the end time (`end`), which a run that fails or is
  stopped never writes;
- `log.N`: the authors' own log from container N, with its timestamps;
- `logreg_*`: their output, one folder per metric, number of systems and
  number of topics, one file per run and effect step.

The grid in the script is the timing cell: one cell at its most
expensive setting (10 systems, 50 topics), effect step 0 only, with 16
simulations per run, the fewest that give the 2,000 simulations per cell
README section 8 asks for (129 * 16 = 2,064). Its time sets S and the
effect steps in README section 8, which are then written into the
script in a commit of their own. The authors' code is unseeded, so the
committed folder is the record of the run.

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
