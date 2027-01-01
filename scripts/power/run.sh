#!/bin/bash
#
# The power analysis of a run, at alpha or at thresholds calibrated on
# another run: thresholds.jl if calibrated, measures.jl, bootstrap.jl if
# calibrated, judge.jl, then near-zero.jl at alpha or check-calibration.jl
# if calibrated. See README.md.
#

set -eu

ROOT=`git rev-parse --show-toplevel`

export JULIA_PROJECT=$ROOT
export JULIA_NUM_THREADS=auto

now() {
    date --utc +%Y-%m-%dT%H:%M:%SZ
}

# The plan's values (README section 8, "Power at equal achieved error and
# per pair").
_alpha=0.05
_floor=0.04
_margin=3
_power=0.1
_ceiling=0.95
_max_step=0.15
_resamples=200
_seed=5

while getopts 'r:c:o:h' option; do
    case $option in
        r) _run=$OPTARG ;;
        c) _calibration=$OPTARG ;;
        o) _output=$OPTARG ;;
        h)
            cat <<EOF
Usage: $0 -r RUN [-c CALIBRATION] -o OUTPUT
 -r Folder of a run with records/ and tukey/
 -c Run at step 0 to calibrate the thresholds on; without it, alpha
 -o Folder to write measures.csv, comparisons.csv, verdicts.csv, run.json
    and log to; near-zero.csv at alpha; thresholds.csv, bootstrap.csv,
    covariance.csv and calibration-check.csv if calibrated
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

# The commit the analysis runs at, dirty only if its code differs from
# it: results written by an earlier analysis do not count.
commit=`git rev-parse HEAD`
code=(
    $ROOT/scripts/power
    $ROOT/Project.toml
    $ROOT/Manifest.toml
)
if [ -n "`git status --porcelain -- ${code[@]}`" ]; then
    commit=$commit-dirty
fi

record=$_output/run.json
jq --null-input \
   --arg start `now` \
   --arg commit $commit \
   --arg julia "`julia --version`" \
   --arg threads `julia --eval 'print(Threads.nthreads())'` \
   --arg run $_run \
   --arg calibration "${_calibration:-}" \
   --arg alpha $_alpha \
   --arg floor $_floor \
   --arg margin $_margin \
   --arg power $_power \
   --arg ceiling $_ceiling \
   --arg max_step $_max_step \
   --arg resamples $_resamples \
   --arg seed $_seed \
   '{
      start: $start,
      commit: $commit,
      julia: $julia,
      threads: ($threads | tonumber),
      run: $run,
      calibration: (if $calibration == "" then null else $calibration end),
      plan: {
        alpha: ($alpha | tonumber),
        floor: (if $calibration == "" then null
                else ($floor | tonumber) end),
        margin: ($margin | tonumber),
        power: ($power | tonumber),
        ceiling: ($ceiling | tonumber),
        max_step: ($max_step | tonumber),
        resamples: (if $calibration == "" then null
                    else ($resamples | tonumber) end),
        seed: (if $calibration == "" then null
               else ($seed | tonumber) end)
      }
    }' \
   > $record

# The threshold options of measures.jl and judge.jl: alpha, or the
# thresholds calibrated on the other run.
if [ -z ${_calibration:-} ]; then
    _measure_at="--alpha $_alpha"
    _judge_at=$_measure_at
else
    julia $ROOT/scripts/power/thresholds.jl \
        --run $_calibration \
        --level $_alpha \
        --floor $_floor \
        --output $_output/thresholds.csv \
        2>> $_output/log
    _measure_at="--thresholds $_output/thresholds.csv"
    _judge_at="$_measure_at --bootstrap $_output/bootstrap.csv \
        --covariance $_output/covariance.csv"
fi

julia $ROOT/scripts/power/measures.jl \
    --run $_run \
    $_measure_at \
    --output $_output \
    2>> $_output/log
if [ -n "${_calibration:-}" ]; then
    julia $ROOT/scripts/power/bootstrap.jl \
        --run $_run \
        --calibration $_calibration \
        --level $_alpha \
        --floor $_floor \
        --resamples $_resamples \
        --seed $_seed \
        --output $_output/bootstrap.csv \
        --covariance $_output/covariance.csv \
        2>> $_output/log
fi
julia $ROOT/scripts/power/judge.jl \
    --comparisons $_output/comparisons.csv \
    --margin $_margin \
    --power $_power \
    --ceiling $_ceiling \
    --max-step $_max_step \
    $_judge_at \
    > $_output/verdicts.csv \
    2>> $_output/log

# Question 1's second part belongs to alpha; the calibration's check to
# the calibrated thresholds.
if [ -z "${_calibration:-}" ]; then
    julia $ROOT/scripts/power/near-zero.jl \
        --measures $_output/measures.csv \
        --margin $_margin \
        --power $_power \
        --max-step $_max_step \
        > $_output/near-zero.csv \
        2>> $_output/log
else
    julia $ROOT/scripts/power/check-calibration.jl \
        --measures $_output/measures.csv \
        --thresholds $_output/thresholds.csv \
        --margin $_margin \
        > $_output/calibration-check.csv \
        2>> $_output/log
fi

tmp=`mktemp`
jq --arg end `now` '.end = $end' $record > $tmp
mv $tmp $record
