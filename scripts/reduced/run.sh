#!/bin/sh
# The authors' simulation experiment at a reduced scale (issue #18), from
# anywhere in the repository.
#
#     sh scripts/reduced/run.sh RUNS QRELS LIST
#
# RUNS is the directory of gzipped TREC-8 run files fetched by
# scripts/trec8/fetch-runs.sh, QRELS the qrels file written by
# scripts/trec8/fetch-qrels.sh, and LIST a file naming the run files to
# use (input.RUNID.gz), one per line. The runs stay on the maintainer's
# machine (README section 8, "The replication data"): the listed ones are
# unzipped to a temporary directory, which is all the container sees.
# Their parser reads plain text only, and their plotting scripts take the
# unzipped names, input.RUNID.
#
# Needs Docker. Builds the image of the authors' code, patched so that its
# grid is set by the values below (docker/otero/grid.patch), and runs their
# simulation experiment. Each run writes a new folder,
# results/reduced/YYYYMMDD-HHMMSS, holding:
#
#     log      date, commit, image, Java version, the grid, the runs
#              used, the authors' own log with its timestamps, and the
#              time the run finished
#     logreg_* their output, one folder per metric, number of systems and
#              number of topics, one file per run and effect step
#
# The grid below is the timing cell: one cell at its most expensive
# setting (10 systems, 50 topics), effect step 0 only, and 100
# simulations. Its time per simulation sets R, S and the effect steps in
# README section 8, which are then written here in a commit of their own.
# The authors' code is unseeded, so the committed folder is the record of
# the run.

set -eu

ROOT=`git rev-parse --show-toplevel`

_runs=$1
_qrels=$2
_list=$3
_out=$ROOT/results/reduced/`date +%Y%m%d-%H%M%S`

_simulations=100
_metrics=MAP
_systems=10
_topics=50
_es_step=0.005
_es_bound=0

echo "[ `date` ] $_out" >&2

_selected=`mktemp -d`
trap "rm -r $_selected" EXIT
while read run; do
    gzip --decompress --stdout $_runs/$run > $_selected/`basename $run .gz`
done < $_list

mkdir --parents $_out
docker build --quiet --tag otero $ROOT/docker/otero > /dev/null
cat <<EOF > $_out/log
date: $(date -u +%Y-%m-%dT%H:%M:%SZ)
commit: $(git describe --always --dirty --abbrev=40)
image: $(docker image inspect otero --format '{{.Id}}')
java: $(docker run --rm otero java -version 2>&1 | head -n 1)
simulations: $_simulations
metrics: $_metrics
systems: $_systems
topics: $_topics
es step: $_es_step
es bound: $_es_bound
qrels: $(shasum -a 256 $_qrels | cut -d ' ' -f 1)
runs: $(ls $_selected | wc -l | tr -d ' ')
$(ls $_selected | sed 's/^/    /')
EOF

jar=/opt/otero/target/ecir25-1.0-jar-with-dependencies.jar
docker run \
       --rm \
       --volume $_selected:/runs:ro \
       --volume $_qrels:/qrels:ro \
       --volume $_out:/out \
       otero \
       java \
       -Dsimulations=$_simulations \
       -Dmetrics=$_metrics \
       -Dsystems=$_systems \
       -Dtopics=$_topics \
       -Des.step=$_es_step \
       -Des.bound=$_es_bound \
       -cp $jar org.irlab.ecir25.experiment.Main \
       -e simulation -c trec8 -r /runs -q /qrels -o /out \
       >> $_out/log 2>&1
echo "finished: $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> $_out/log
