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

# The plan's values, the same for every run.
_simulations=64
_es_step=0.03
_es_bound=0.155
_trials=100000

while getopts 'r:q:h' option; do
    case $option in
        r) _runs=$OPTARG ;;
        q) _qrels=$OPTARG ;;
        h)
            cat <<EOF
Usage: $0 -r RUNS -q QRELS [RUN ...]
 -r Directory of the gzipped run files, as for run.sh
 -q Qrels file, as for run.sh
 RUN One or more of C, D, E and F, made in the order given (default: all
     four, in that order)
EOF
            exit 0
            ;;
        *)
            exit 1
            ;;
    esac
done
shift $((OPTIND - 1))

if [ -z ${_runs:-} ] || [ -z ${_qrels:-} ]; then
    echo "$0: -r and -q are required (-h for help)" >&2
    exit 1
fi

# The folders of the runs made so far, to find the one run.sh makes.
folders() {
    find $ROOT/results/reduced -mindepth 1 -maxdepth 1 -type d \
         -name '[0-9]*-[0-9]*' | sort
}

for run in ${@:-C D E F}; do
    # Each run's arrangement (as -S lists), its numbers of systems, its
    # seed and the library's seed, as the plan fixes them.
    case $run in
        C)
            _systems=3,5,10
            _shifts="-S 0,0,1 -S -2,-2,-1,0,1 -S -4,-4,-3,-2,-1,0,1,2,3,4"
            _seed=6
            _library=7
            ;;
        D)
            _systems=3,5,10
            _shifts="-S 0,1,1 -S -2,-1,0,1,1 -S -4,-3,-2,-1,0,1,2,3,4,4"
            _seed=8
            _library=9
            ;;
        E)
            _systems=5,10
            _shifts="-S 0,0,0,1,2 -S 0,0,0,0,0,1,2,3,4,5"
            _seed=10
            _library=11
            ;;
        F)
            _systems=5,10
            _shifts="-S 0,0,1,1,1 -S 0,0,0,0,0,1,1,1,1,1"
            _seed=12
            _library=13
            ;;
        *)
            echo "$0: no run $run (C, D, E or F)" >&2
            exit 1
            ;;
    esac

    before=`folders`
    $ROOT/scripts/reduced/run.sh \
        -r $_runs \
        -q $_qrels \
        -n $_simulations \
        -y $_systems \
        -e $_es_step \
        -b $_es_bound \
        -s $_seed \
        $_shifts \
        -R \
        -T
    folder=`folders | grep -v -x -F "$before"`
    if [ `echo "$folder" | wc -l` -ne 1 ]; then
        echo "$0: run $run: cannot tell which folder run.sh made" >&2
        exit 1
    fi

    julia --threads=auto $ROOT/scripts/records/tukey.jl \
        --run $folder \
        --trials $_trials \
        --seed $_library
    julia $ROOT/scripts/records/check.jl --run $folder

    echo "run $run: $folder"
done
