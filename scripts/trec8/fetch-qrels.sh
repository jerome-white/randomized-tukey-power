#!/bin/sh
# Fetches the TREC-8 ad hoc qrels from NIST's public data area (issue #17),
# from anywhere in the repository.
#
#     sh scripts/trec8/fetch-qrels.sh DEST
#
# Downloads qrels.trec8.adhoc.parts1-5.tar.gz to DEST and checks it
# against data/trec8/qrels.sha256. The first run, when that file does not
# exist yet, writes it instead; it is then committed. The archive's parts
# are joined into DEST/qrels.trec8.adhoc, the single qrels file the
# authors' code takes (-q).

set -eu

ROOT=`git rev-parse --show-toplevel`

_dest=$1
_url=https://trec.nist.gov/data/qrels_eng/qrels.trec8.adhoc.parts1-5.tar.gz
_archive=`basename $_url`
_record=$ROOT/data/trec8/qrels.sha256

mkdir -p $_dest
cd $_dest
wget --no-clobber $_url
if [ -e $_record ]; then
    shasum -a 256 -c $_record
else
    shasum -a 256 $_archive > $_record
fi

_parts=`mktemp -d`
trap "rm -r $_parts" EXIT
tar -xzf $_archive -C $_parts
find $_parts -type f | sort | xargs cat > qrels.trec8.adhoc
