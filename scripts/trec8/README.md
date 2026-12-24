# Fetch Runs

```bash
./fetch-runs.sh -u USER -o DIR [-p PASSWORD] [-w SECONDS]
```

Fetches the 129 TREC-8 ad hoc run files from NIST's results area and
checks them against the expected checksums in this repository
([data/trec8/runs.sha256](../../data/trec8/runs.sha256)). If files already exist and all checksums
match, nothing is done.

The username and password (`-u ... -p ...`) come from the login NIST
gives on request, after its agreement on the dissemination of TREC
results is signed (README section 8, "The replication data"). If `-p`
is not specified, the script will ask for it before downloading (see
`wget --password`).

Runs are kept in DIR (`-o`). They are not meant to be tracked in git,
nor redistributed.

The TREC server does not list the folder, so the files are named in
[data/trec8/run-urls.txt](../../data/trec8/run-urls.txt), containing the links on the public page
[https://pages.nist.gov/trec-browser/trec8/adhoc/runs/](https://pages.nist.gov/trec-browser/trec8/adhoc/runs/)
as of 2026-12-23. [data/trec8/runs.sha256](../../data/trec8/runs.sha256) holds the SHA-256 of each
file, recorded by the maintainer from the files first downloaded. If
DIR already passes the checksum test, nothing is fetched. Otherwise
the files missing from DIR are fetched, one at a time with a pause
between them, and DIR is checked again. A file that still fails is
named; delete it and run again to fetch it anew.
