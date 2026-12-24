# Reduced simulation run

```bash
./run.sh -r RUNS -q QRELS [-l LIST]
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
- LIST (`-l`) is a file naming the run files to use (`input.RUNID.gz`),
  one per line. Without it, all 129 runs named in
  [data/trec8/run-urls.txt](../../data/trec8/run-urls.txt) are used, as
  the rule on issue #18 requires; a LIST is for the timing run.

The runs stay on the maintainer's machine (README section 8, "The
replication data"): the listed ones are unzipped to a temporary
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
  image, Java version, the grid, the qrels' SHA-256, the run files used
  (`runs`, as listed in LIST), and the end time (`end`), which a
  run that fails never writes;
- `log`: the authors' own log, with its timestamps;
- `logreg_*`: their output, one folder per metric, number of systems and
  number of topics, one file per run and effect step.

The grid in the script is the timing cell: one cell at its most
expensive setting (10 systems, 50 topics), effect step 0 only, and 100
simulations. Its time per simulation sets R, S and the effect steps in
README section 8, which are then written into the script in a commit of
their own. The authors' code is unseeded, so the committed folder is
the record of the run.
