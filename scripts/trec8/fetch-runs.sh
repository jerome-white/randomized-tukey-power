#!/bin/sh
# Fetches the 129 TREC-8 ad hoc run files from NIST's results area (issue
# #17), from anywhere in the repository.
#
#     sh scripts/trec8/fetch-runs.sh USER DEST
#
# USER is the login NIST gives on request, after its agreement on the
# dissemination of TREC results is signed (README section 8, "The
# replication data"); wget asks for the password once. DEST is where the
# runs are kept, outside version control: they are not redistributed.
#
# The server does not list the folder, so the files are named in
# data/trec8/run-urls.txt, the links on the public page
# https://pages.nist.gov/trec-browser/trec8/adhoc/runs/ as of 2026-12-23.
# They are fetched one at a time with a pause between them, and files
# already in DEST are skipped. Check the result with check-runs.sh.

set -eu

ROOT=`git rev-parse --show-toplevel`

_user=$1
_dest=$2

mkdir -p $_dest
wget \
    --no-clobber \
    --wait=2 \
    --user=$_user \
    --ask-password \
    --directory-prefix=$_dest \
    --input-file=$ROOT/data/trec8/run-urls.txt
