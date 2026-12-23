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

out=results/crosscheck
permutations=2000000
julia="${JULIA:-julia}"
jar=/opt/otero/target/ecir25-1.0-jar-with-dependencies.jar

mkdir -p "$out"
docker build -q -t otero docker/otero > /dev/null
{
    echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "commit: $(git describe --always --dirty --abbrev=40)"
    echo "permutations: $permutations"
    echo "image: $(docker image inspect otero --format '{{.Id}}')"
    echo "julia: $("$julia" --version)"
    echo "java: $(docker run --rm otero java -version 2>&1 | head -n 1)"
} > "$out/run.txt"

"$julia" --project=. scripts/crosscheck/matrix.jl "$out" "$permutations" \
    2>> "$out/run.txt"
docker run --rm -v "$(cd "$out" && pwd):/data" otero \
    java -cp "/opt/crosscheck:$jar" CrossCheck /data/matrix.csv \
    "$permutations" > "$out/pvalues-java.csv" 2>> "$out/run.txt"
"$julia" --project=. scripts/crosscheck/compare.jl "$out" "$permutations" \
    > "$out/verdict.txt"
cat "$out/verdict.txt"
