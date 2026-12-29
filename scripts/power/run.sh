#!/bin/bash

ROOT=`git rev-parse --show-toplevel`

export JULIA_PROJECT=$ROOT
export JULIA_NUM_THREADS=auto

julia $ROOT/scripts/power/measures.jl \
    --run $ROOT/results/reduced/20261229-005225 \
    --alpha 0.05 \
    --output $ROOT/results/power/alpha
julia $ROOT/scripts/power/judge.jl \
    --measures $ROOT/results/power/alpha/measures.csv \
    --comparisons $ROOT/results/power/alpha/comparisons.csv \
    --margin 3 \
    --power 0.1 \
    --ceiling 0.95 \
    --max-step 0.15 \
    > $ROOT/results/power/alpha/verdicts.csv
