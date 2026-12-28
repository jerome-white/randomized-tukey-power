#!/bin/bash
#
# Fetches the TREC-8 ad hoc qrels from NIST's public data area.
#

set -eu

ROOT=`git rev-parse --show-toplevel`
URL=https://trec.nist.gov/data/qrels_eng/qrels.trec8.adhoc.parts1-5.tar.gz

_archive=`basename $URL`
_record=$ROOT/data/trec8/qrels.sha256

while getopts 'o:h' option; do
    case $option in
        o) _output=$OPTARG ;;
        h)
            cat <<EOF
Usage: $0 -o DIR
 -o Output directory
EOF
            exit 0
            ;;
        *)
            exit 1
            ;;
    esac
done

if [ -z ${_output:-} ]; then
    echo "$0: -o is required (-h for help)" >&2
    exit 1
fi
if [ ! -e $_record ]; then
    echo "$0: no recorded checksum in $_record" >&2
    exit 1
fi

scratch=`mktemp --directory`
trap "rm --recursive --force $scratch" EXIT

wget --output-document=$scratch/$_archive $URL
(cd $scratch && sha256sum --check $_record)

qrels=`mktemp --directory --tmpdir=$scratch`
tar --extract --gzip --file $scratch/$_archive --directory $qrels
mkdir --parents $_output
find $qrels -type f \
    | sort \
    | xargs cat > $_output/qrels.trec8.adhoc
