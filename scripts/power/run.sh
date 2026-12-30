#!/bin/bash
#
# The power analysis of a run at alpha: measures.jl, then judge.jl. See
# README.md.
#

set -eu

ROOT=`git rev-parse --show-toplevel`

export JULIA_PROJECT=$ROOT
export JULIA_NUM_THREADS=auto

# The plan's values (README section 8, "Power at equal achieved error and
# per pair").
_alpha=0.05
_margin=3
_power=0.1
_ceiling=0.95
_max_step=0.15

while getopts 'r:o:h' option; do
    case $option in
        r) _run=$OPTARG ;;
        o) _output=$OPTARG ;;
        h)
            cat <<EOF
Usage: $0 -r RUN -o OUTPUT
 -r Folder of a run with records/ and tukey/
 -o Folder to write measures.csv, comparisons.csv, verdicts.csv and log to
EOF
            exit 0
            ;;
        *)
            exit 1
            ;;
    esac
done

if [ -z ${_run:-} ] || [ -z ${_output:-} ]; then
    echo "$0: -r and -o are required (-h for help)" >&2
    exit 1
fi

mkdir --parents $_output
cat <<EOF >> $_output/log
date: `date --utc +%Y-%m-%dT%H:%M:%SZ`
commit: `git describe --always --dirty --abbrev=40`
run: $_run
EOF
julia $ROOT/scripts/power/measures.jl \
    --run $_run \
    --alpha $_alpha \
    --output $_output \
    2>> $_output/log
julia $ROOT/scripts/power/judge.jl \
    --measures $_output/measures.csv \
    --comparisons $_output/comparisons.csv \
    --margin $_margin \
    --power $_power \
    --ceiling $_ceiling \
    --max-step $_max_step \
    > $_output/verdicts.csv \
    2>> $_output/log
