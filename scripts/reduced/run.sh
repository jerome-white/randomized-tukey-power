#!/bin/bash
#
# The authors' simulation experiment at a reduced scale. See README.md.
#

set -eu

ROOT=`git rev-parse --show-toplevel`

now() {
    date --utc +%Y-%m-%dT%H:%M:%SZ
}

_output=$ROOT/results/reduced/`date +%Y%m%d-%H%M%S`

_simulations=16
_metrics=MAP
_systems=3,5,10
_topics=10,30,50
_es_step=0.005
_es_bound=0.255

while getopts 'r:q:s:h' option; do
    case $option in
        r) _runs=$OPTARG ;;
        q) _qrels=`realpath $OPTARG` ;;
        s) _seed=$OPTARG ;;
        h)
            cat <<EOF
Usage: $0 -r RUNS -q QRELS [-s SEED]
 -r Directory of the gzipped run files
 -q Qrels file
 -s Base seed of the simulations (default: unseeded)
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

cpus=`docker info --format '{{.NCPU}}'`

echo "[ `date` ] $_output" >&2

selected=`mktemp --directory`
container=
cleanup() {
    if [ -n "$container" ]; then
        docker kill $container > /dev/null 2>&1 || true
    fi
    rm --recursive $selected
}

trap cleanup EXIT
trap 'exit 130' INT TERM
while read url; do
    run=`basename $url .gz`
    gzip --decompress --stdout $_runs/$run.gz > $selected/$run
done < $ROOT/data/trec8/run-urls.txt

mkdir --parents $_output
docker build --quiet --tag otero $ROOT/docker/otero > /dev/null

record=$_output/run.json
jq --null-input \
   --arg start `now` \
   --arg commit `git describe --always --dirty --abbrev=40` \
   --arg image `docker image inspect otero --format '{{.Id}}'` \
   --arg java "`docker run --rm otero java -version 2>&1 | head --lines=1`" \
   --arg simulations $_simulations \
   --arg metrics $_metrics \
   --arg systems $_systems \
   --arg topics $_topics \
   --arg es_step $_es_step \
   --arg es_bound $_es_bound \
   --arg cpus $cpus \
   --arg seed "${_seed:-}" \
   --arg qrels `sha256sum $_qrels | cut --delimiter=' ' --fields=1` \
   --rawfile runs $ROOT/data/trec8/run-urls.txt \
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
      cpus: ($cpus | tonumber),
      seed: (if $seed == "" then null else $seed end),
      qrels_sha256: $qrels,
      runs: ($runs | split("\n") | map(select(. != "") | sub(".*/"; "")))
    }' \
   > $record

jar=/opt/otero/target/ecir25-1.0-jar-with-dependencies.jar
container=otero-`basename $_output`
docker run \
       --rm \
       --name $container \
       --volume $selected:/runs:ro \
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
       ${_seed:+-Dseed=$_seed} \
       -cp $jar org.irlab.ecir25.experiment.Main \
       -e simulation \
       -c trec8 \
       -r /runs \
       -q /qrels \
       -o /out \
       > $_output/log 2>&1 &

# Waited for in the background, so that a stop (Ctrl-C) reaches the trap,
# which kills the container.
if ! wait $!; then
    echo "$0: the container failed; see $_output/log" >&2
    exit 1
fi
container=

tmp=`mktemp`
jq --arg end `now` '.end = $end' $record > $tmp
mv $tmp $record
