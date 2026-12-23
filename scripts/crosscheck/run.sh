#!/bin/sh
# Cross-check of the authors' randomized Tukey HSD against the library
# (issue #19): all three steps, from anywhere in the repository.
#
#     sh scripts/crosscheck/run.sh
#
# Needs julia on the PATH and Docker. Builds the image of the authors' code,
# writes the matrix and the library's p-values, runs the authors' test on
# the same matrix, and compares. Each run writes a new folder,
# results/crosscheck/YYYYMMDD-HHMMSS, holding:
#
#     log             date, commit, permutations, image, Julia and Java
#                     versions, both timings and the verdict
#     matrix.csv      the score matrix
#     julia.csv       the library's p-values
#     java.csv        the authors' p-values
#     comparison.csv  the comparison, one line per pair
#
# The permutation count and the agreement margin are set once, below. The
# authors' code is unseeded, so a rerun gives different p-values on their
# side; the committed folder is the record of the run.

set -eu

ROOT=`git rev-parse --show-toplevel`
export JULIA_PROJECT=$ROOT

_out=$ROOT/results/crosscheck/`date +%Y%m%d-%H%M%S`
_permutations=2000000
_stderr_margin=3

echo "[ `date` ] $_out" >&2

mkdir --parents $_out
docker build --quiet --tag otero $ROOT/docker/otero > /dev/null
cat <<EOF > $_out/log
date: $(date -u +%Y-%m-%dT%H:%M:%SZ)
commit: $(git describe --always --dirty --abbrev=40)
permutations: $_permutations
image: $(docker image inspect otero --format '{{.Id}}')
julia: $(julia --version)
java: $(docker run --rm otero java -version 2>&1 | head -n 1)
EOF

pvalues_julia=$_out/julia.csv
julia $ROOT/scripts/crosscheck/matrix.jl \
      --trials $_permutations \
      --matrix-csv $_out/matrix.csv \
      > $pvalues_julia \
      2>> $_out/log

jar=/opt/otero/target/ecir25-1.0-jar-with-dependencies.jar
pvalues_java=$_out/java.csv
docker run \
       --rm \
       --volume $_out:/data otero \
       java -cp /opt/crosscheck:$jar CrossCheck /data/matrix.csv \
       $_permutations \
       > $pvalues_java \
       2>> $_out/log

julia $ROOT/scripts/crosscheck/compare.jl \
      --pvalues-julia $pvalues_julia \
      --pvalues-java $pvalues_java \
      --permutations $_permutations \
      --margin $_stderr_margin \
      > $_out/comparison.csv \
      2>> $_out/log
