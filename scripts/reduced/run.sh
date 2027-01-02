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
_record_digits=8

while getopts 'r:q:n:m:y:t:e:b:s:S:RTh' option; do
    case $option in
        r) _runs=$OPTARG ;;
        q) _qrels=`realpath $OPTARG` ;;
        n) _simulations=$OPTARG ;;
        m) _metrics=$OPTARG ;;
        y) _systems=$OPTARG ;;
        t) _topics=$OPTARG ;;
        e) _es_step=$OPTARG ;;
        b) _es_bound=$OPTARG ;;
        s) _seed=$OPTARG ;;
        S)
            _count=${OPTARG%%=*}
            _list=${OPTARG#*=}
            _shift_options="${_shift_options:-} -Dshifts.$_count=$_list"
            _shift_record="${_shift_record:-}${_shift_record:+;}$OPTARG"
            ;;
        R) _records=true ;;
        T) _skip_tukey=true ;;
        h)
            cat <<EOF
Usage: $0 -r RUNS -q QRELS [-n S] [-m METRICS] [-y SYSTEMS] [-t TOPICS]
          [-e STEP] [-b BOUND] [-s SEED] [-S M=SHIFTS ...] [-R] [-T]
 -r Directory of the gzipped run files
 -q Qrels file
 -n Simulations per run (default: $_simulations)
 -m Metrics, comma-separated (default: $_metrics)
 -y Numbers of systems, comma-separated (default: $_systems)
 -t Numbers of topics, comma-separated (default: $_topics)
 -e Effect step (default: $_es_step)
 -b Effect bound: steps run while at most this (default: $_es_bound)
 -s Base seed of the simulations (default: unseeded)
 -S The M systems' shift multipliers, comma-separated, for example
    -S 3=0,0,1; one -S per number of systems (default: the authors'
    equal spacing; see README.md)
 -R Write a record of every simulation (see README.md)
 -T Skip the authors' randomized Tukey HSD (see README.md)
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
trap "rm --recursive $selected" EXIT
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
   --arg shifts "${_shift_record:-}" \
   --arg records ${_records:-false} \
   --arg skip_tukey ${_skip_tukey:-false} \
   --arg record_digits $_record_digits \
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
        es_bound: ($es_bound | tonumber),
        shifts: ($shifts
                 | if . == "" then {} else split(";")
                   | map(split("=")
                         | {key: .[0],
                            value: (.[1] | split(",") | map(tonumber))})
                   | from_entries end)
      },
      cpus: ($cpus | tonumber),
      seed: (if $seed == "" then null else $seed end),
      records: ($records == "true"),
      tukey: ($skip_tukey != "true"),
      record_digits: (if $records == "true"
                      then ($record_digits | tonumber) else null end),
      qrels_sha256: $qrels,
      runs: ($runs | split("\n") | map(select(. != "") | sub(".*/"; "")))
    }' \
   > $record

jar=/opt/otero/target/ecir25-1.0-jar-with-dependencies.jar
docker run \
       --rm \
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
       ${_shift_options:-} \
       ${_records:+-Drecords=true -Drecords.digits=$_record_digits} \
       ${_skip_tukey:+-Dtukey=false} \
       -cp $jar org.irlab.ecir25.experiment.Main \
       -e simulation \
       -c trec8 \
       -r /runs \
       -q /qrels \
       -o /out \
       > $_output/log 2>&1

tmp=`mktemp`
jq --arg end `now` '.end = $end' $record > $tmp
mv $tmp $record
