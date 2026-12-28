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
