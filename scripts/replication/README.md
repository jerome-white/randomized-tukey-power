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

- `--run` is the folder of one run: the `logreg_*` folders in it are
  read, one per metric, number of systems and number of topics, with
  one file per TREC run and effect step.
- `--chunks-per-thread` (default 4) splits the files into that many
  chunks per thread, so that threads that finish early take more. The
  files are read on all the threads Julia is started with
  (`--threads=auto` uses every core).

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

A summary goes to standard error. The script stops if a file is not a
header and one line of rates, if a file lists other tests than the rest
of its cell, or if the cells do not all average the same number of
runs.
