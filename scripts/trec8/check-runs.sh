#!/bin/sh
# Records and checks the TREC-8 run files fetched by fetch-runs.sh (issue
# #17), from anywhere in the repository.
#
#     sh scripts/trec8/check-runs.sh RUNS
#
# RUNS is the directory of the gzipped run files. Writes, in data/trec8:
#
#     runs.sha256  the SHA-256 of each file, as shasum prints it, so a
#                  copy can be checked with shasum -a 256 -c
#     runs.csv     per run: lines, topics, and the fewest and most lines
#                  of any one topic
#
# and fails if a file is not valid gzip or if the files differ from the
# ones named in run-urls.txt.

set -eu

ROOT=`git rev-parse --show-toplevel`

_runs=$1
_record=$ROOT/data/trec8

_expected=`sed 's|.*/||' $_record/run-urls.txt | sort`
_found=`ls $_runs | sort`
if [ "$_expected" != "$_found" ]; then
    echo "the files in $_runs differ from run-urls.txt" >&2
    exit 1
fi

cd $_runs
for f in $_found; do
    gzip -t $f
done
shasum -a 256 $_found > $_record/runs.sha256

echo "run,lines,topics,min_lines_per_topic,max_lines_per_topic" \
     > $_record/runs.csv
for f in $_found; do
    gzip -cd $f | awk -v run=$f '
        { lines[$1]++; n++ }
        END {
            min = -1; max = 0; topics = 0
            for (t in lines) {
                topics++
                if (min < 0 || lines[t] < min) min = lines[t]
                if (lines[t] > max) max = lines[t]
            }
            print run "," n "," topics "," min "," max
        }'
done >> $_record/runs.csv
