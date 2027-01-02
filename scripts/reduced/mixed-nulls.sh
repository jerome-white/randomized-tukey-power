#!/bin/bash
#
# The runs for #41: runs C to F of the plan in README section 8, "Error
# control under mixed nulls", each made with run.sh and followed by the
# library's randomized Tukey HSD (tukey.jl) and the check of its records
# (check.jl). See README.md, "The runs for #41".
#

set -eu

ROOT=`git rev-parse --show-toplevel`

export JULIA_PROJECT=$ROOT
export JULIA_NUM_THREADS=auto

# The folders of the runs made so far, to find the one run.sh makes.
folders() {
    find $ROOT/results/reduced \
         -mindepth 1 \
         -maxdepth 1 \
         -type d \
         -name '[0-9]*-[0-9]*'
}

mkopts() {
    local a
    for a in ${@:2}; do
        printf '%s %s ' $1 $a
    done
}

#
# The plan's values, the same for every run.
#
_simulations=64
_es_step=0.03
_es_bound=0.155
_trials=100000
_experiment=()

while getopts 'r:q:e:h' option; do
    case $option in
        r) _runs=$OPTARG ;;
        q) _qrels=$OPTARG ;;
        e) _experiment+=( $OPTARG ) ;;
        h)
            cat <<EOF
Usage: $0 -r RUNS -q QRELS -e EXPERIMENT [-e EXPERIMENT ...]
 -r Directory of the gzipped run files, as for run.sh
 -q Qrels file, as for run.sh
 -e A run of the plan to make: C, D, E or F; once per run, made in
    the order given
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

for e in ${_experiment[@]}; do
    e_log="experiment $e"
    echo "[ `date` ] $e_log"

    # Each run's arrangement (as -S lists), its numbers of systems,
    # its seed and the library's seed, as the plan fixes them.
    case $e in
        C)
            _systems=(
                3
                5
                10
            )
            _shifts=(
                0,0,1
                -2,-2,-1,0,1
                -4,-4,-3,-2,-1,0,1,2,3,4
            )
            _seed=6
            _library=7
            ;;
        D)
            _systems=(
                3
                5
                10
            )
            _shifts=(
                0,1,1
                -2,-1,0,1,1
                -4,-3,-2,-1,0,1,2,3,4,4
            )
            _seed=8
            _library=9
            ;;
        E)
            _systems=(
                5
                10
            )
            _shifts=(
                0,0,0,1,2
                0,0,0,0,0,1,2,3,4,5
            )
            _seed=10
            _library=11
            ;;
        F)
            _systems=(
                5
                10
            )
            _shifts=(
                0,0,1,1,1
                0,0,0,0,0,1,1,1,1,1
            )
            _seed=12
            _library=13
            ;;
        *)
            echo "$0: no experiment $e (C, D, E or F)" >&2
            exit 1
            ;;
    esac

    before=`folders`
    shifts=( `mkopts -S ${_shifts[@]}` )
    # run.sh takes its numbers of systems as one comma-separated list.
    systems=$(IFS=,; echo "${_systems[*]}")
    $ROOT/scripts/reduced/run.sh ${shifts[@]} \
        -y $systems \
        -r $_runs \
        -q $_qrels \
        -n $_simulations \
        -e $_es_step \
        -b $_es_bound \
        -s $_seed \
        -R \
        -T
    fld=`folders | grep --invert-match --line-regexp --fixed-strings "$before"`
    lines=`echo "$fld" | wc --lines`
    if [ $lines -ne 1 ]; then
        echo "$0: experiment $e: cannot tell which folder run.sh made" >&2
        exit 1
    fi

    julia $ROOT/scripts/records/tukey.jl \
        --run $fld \
        --trials $_trials \
        --seed $_library
    julia $ROOT/scripts/records/check.jl --run $fld

    echo "[ `date` ] $e_log -> $fld"
done
