#!/bin/sh
# Cross-check of the authors' randomized Tukey HSD against the library
# (issue #19): all three steps, from the repository's root.
#
#     sh scripts/crosscheck/run.sh
#
# Builds the image of the authors' code, writes the matrix and the
# library's p-values, runs the authors' test on the same matrix, and
# compares. Output goes to results/crosscheck.

set -eu

out=results/crosscheck
julia="${JULIA:-julia}"

docker build -q -t otero docker/otero
"$julia" --project=. scripts/crosscheck/matrix.jl "$out"
jar=/opt/otero/target/ecir25-1.0-jar-with-dependencies.jar
docker run --rm -v "$PWD/$out:/data" otero \
    java -cp "/opt/crosscheck:$jar" CrossCheck /data/matrix.csv 100000 \
    > "$out/pvalues-java.csv"
"$julia" --project=. scripts/crosscheck/compare.jl "$out"
