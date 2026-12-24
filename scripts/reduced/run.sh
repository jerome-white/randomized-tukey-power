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
Usage: $0 -r RUNS -q QRELS [-l LIST]
 -r Directory of the gzipped run files
 -q Qrels file
 -l File naming the run files to use, one per line (default: all 129)
EOF
            exit 0
            ;;
        *)
            exit 1
            ;;
    esac
done

if [ -z ${_runs:-} ] || [ -z ${_qrels:-} ]; then
    echo "$0: -r and -q are required (-h for help)" >&2
    exit 1
fi

echo "[ `date` ] $_output" >&2

_scratch=`mktemp -d`
trap "rm -r $_scratch" EXIT
_selected=$_scratch/runs
mkdir $_selected
if [ -z ${_list:-} ]; then
    _list=$_scratch/list
    sed 's|.*/||' $ROOT/data/trec8/run-urls.txt > $_list
fi
while read run; do
    gzip --decompress --stdout $_runs/$run > $_selected/`basename $run .gz`
done < $_list

mkdir --parents $_output
docker build --quiet --tag otero $ROOT/docker/otero > /dev/null
now() {
    date --utc +%Y-%m-%dT%H:%M:%SZ
}

_record=$_output/run.json
_java=`docker run --rm otero java -version 2>&1 | head --lines=1`
jq --null-input \
   --arg start `now` \
   --arg commit `git describe --always --dirty --abbrev=40` \
   --arg image `docker image inspect otero --format '{{.Id}}'` \
   --arg java "$_java" \
   --arg simulations $_simulations \
   --arg metrics $_metrics \
   --arg systems $_systems \
   --arg topics $_topics \
   --arg es_step $_es_step \
   --arg es_bound $_es_bound \
   --arg qrels `sha256sum $_qrels | cut --delimiter=' ' --fields=1` \
   --rawfile runs $_list \
   '{
      start: $start,
      commit: $commit,
      image: $image,
      java: $java,
      grid: {
        simulations: ($simulations | tonumber),
        metrics: ($metrics | split(",")),
        systems: ($systems | split(",") | map(tonumber)),
        topics: ($topics | split(",") | map(tonumber)),
        es_step: ($es_step | tonumber),
        es_bound: ($es_bound | tonumber)
      },
      qrels_sha256: $qrels,
      runs: ($runs | split("\n") | map(select(. != "")))
    }' \
   > $_record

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
       > $_output/log 2>&1

tmp=`mktemp`
jq --arg end `now` '.end = $end' $_record > $tmp
mv $tmp $_record
