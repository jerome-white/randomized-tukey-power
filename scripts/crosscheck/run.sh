#!/bin/sh
# Cross-check of the authors' randomized Tukey HSD against the library
# (issue #19): all three steps, from the repository's root.
#
#     sh scripts/crosscheck/run.sh
#
# Builds the image of the authors' code, writes the matrix and the
# library's p-values, runs the authors' test on the same matrix, and
# compares. Output goes to results/crosscheck: the matrix, both sets of
# p-values, comparison.csv, verdict.txt, and run.txt recording what produced
# them. The authors' code is unseeded, so a rerun gives different
# p-values on their side; the committed output is the record of the run.
#
# Set JULIA to the julia executable if it is not on the PATH.

set -eu

ROOT=`git rev-parse --show-toplevel`
export JULIA_PROJECT=$ROOT

_out=$ROOT/results/crosscheck/`date +%Y%m%d-%H%M%S`
_permutations=2000000
_stderr_margin=3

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
