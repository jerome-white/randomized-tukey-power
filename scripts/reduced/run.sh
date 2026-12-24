#!/bin/bash
#
# The authors' simulation experiment at a reduced scale. See README.md.
#

set -eu

ROOT=`git rev-parse --show-toplevel`

_output=$ROOT/results/reduced/`date +%Y%m%d-%H%M%S`

_simulations=100
_metrics=MAP
_systems=10
_topics=50
_es_step=0.005
_es_bound=0

while getopts 'r:q:l:h' option; do
    case $option in
        r) _runs=$OPTARG ;;
        q) _qrels=`realpath $OPTARG` ;;
        l) _list=$OPTARG ;;
        h)
            cat <<EOF
Usage: $0 -r RUNS -q QRELS -l LIST
 -r Directory of the gzipped run files
 -q Qrels file
 -l File naming the run files to use, one per line
EOF
            exit 0
            ;;
        *)
            exit 1
            ;;
    esac
done

if [ -z ${_runs:-} ] || [ -z ${_qrels:-} ] || [ -z ${_list:-} ]; then
    echo "$0: -r, -q and -l are required (-h for help)" >&2
    exit 1
fi

echo "[ `date` ] $_output" >&2

_selected=`mktemp -d`
trap "rm -r $_selected" EXIT
while read run; do
    gzip --decompress --stdout $_runs/$run > $_selected/`basename $run .gz`
done < $_list

mkdir --parents $_output
docker build --quiet --tag otero $ROOT/docker/otero > /dev/null
cat <<EOF > $_output/log
date: $(date --utc +%Y-%m-%dT%H:%M:%SZ)
commit: $(git describe --always --dirty --abbrev=40)
image: $(docker image inspect otero --format '{{.Id}}')
java: $(docker run --rm otero java -version 2>&1 | head -n 1)
simulations: $_simulations
metrics: $_metrics
systems: $_systems
topics: $_topics
es step: $_es_step
es bound: $_es_bound
qrels: $(sha256sum $_qrels | cut --delimiter=' ' --fields=1)
runs: $(ls $_selected | wc --lines | tr --delete ' ')
$(ls $_selected | sed 's/^/    /')
EOF

jar=/opt/otero/target/ecir25-1.0-jar-with-dependencies.jar
docker run \
       --rm \
       --volume $_selected:/runs:ro \
       --volume $_qrels:/qrels:ro \
       --volume $_output:/out \
       otero \
       java \
       -Dsimulations=$_simulations \
       -Dmetrics=$_metrics \
       -Dsystems=$_systems \
       -Dtopics=$_topics \
       -Des.step=$_es_step \
       -Des.bound=$_es_bound \
       -cp $jar org.irlab.ecir25.experiment.Main \
       -e simulation \
       -c trec8 \
       -r /runs \
       -q /qrels \
       -o /out \
       >> $_output/log 2>&1
echo "finished: $(date --utc +%Y-%m-%dT%H:%M:%SZ)" >> $_output/log
