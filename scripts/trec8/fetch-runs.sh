#!/bin/bash
#
# Fetches the 129 TREC-8 ad hoc run files from NIST's results area and
# checks them against the checksums in the repository.
#

set -eu

ROOT=`git rev-parse --show-toplevel`
TREC=$ROOT/data/trec8

_urls=$TREC/run-urls.txt
_sha=$TREC/runs.sha256
_wait=2
_password=--ask-password
while getopts 'u:p:w:o:h' option; do
    case $option in
        u) _user=$OPTARG ;;
        p) _password=--password=$OPTARG ;;
        w) _wait=$OPTARG ;;
        o) _output=$OPTARG ;;
        h)
            cat <<EOF
Usage: $0 -u USER -o DIR [-p PASSWORD] [-w SECONDS]
 -u User name given by NIST
 -o Output directory
 -p Password (default: asked for once)
 -w Seconds to wait between retrievals (default $_wait)
EOF
            exit 0
            ;;
        *)
            exit 1
            ;;
    esac
done

if [ -z ${_user:-} ] || [ -z ${_output:-} ]; then
    echo "$0: -u and -o are required (-h for help)" >&2
    exit 1
fi
if [ ! -e $_sha ]; then
    echo "$0: no recorded checksums in $_sha" >&2
    exit 1
fi

check() {
    (cd $_output && sha256sum --check --quiet $_sha)
}

check 2> /dev/null && {
    echo "$_output already holds the checked runs" >&2
    exit 0
}

mkdir --parents $_output
wget $_password \
     --no-clobber \
     --wait=$_wait \
     --user=$_user \
     --directory-prefix=$_output \
     --input-file=$_urls
check
