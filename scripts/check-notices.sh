#!/bin/sh
# Keeps the attribution notices small: fails when a license notice (Licenses/*.md) is larger than 100 KB or the kit's
# source-catalog.json is larger than 400 KB. A notice holds one credit line for each source book.
#
#   scripts/check-notices.sh <folder>...   looks in each folder and everything below it
set -eu

[ $# -gt 0 ] || { echo "Usage: scripts/check-notices.sh <folder>..." >&2; exit 2; }

NOTICES="$(find "$@" -path '*/Licenses/*.md')"
CATALOGS="$(find "$@" -name source-catalog.json)"
if [ -z "$NOTICES" ] || [ -z "$CATALOGS" ]; then
    echo "Checking the notices failed: no Licenses/*.md or no source-catalog.json in $*" >&2
    exit 1
fi

LARGE="$(find "$@" -path '*/Licenses/*.md' -size +102400c; find "$@" -name source-catalog.json -size +409600c)"
if [ -n "$LARGE" ]; then
    echo "Checking the notices failed: larger than a list of credit lines should be:" >&2
    echo "$LARGE" >&2
    exit 1
fi
