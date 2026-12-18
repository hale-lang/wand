#!/bin/sh
# Stamp the build: write which build this is into core/cli.hl, where
# `--version` reads it. The source says `dev`.
#
#   sh version.sh v0.3.0   a named build: "v0.3.0 (1a2b3c4)"
#   sh version.sh          what git says of this checkout: the nearest tag,
#                          the commits since, the commit
#   sh version.sh dev      the source's own word again
set -eu
cd "$(dirname "$0")"
name="${1:-}"
sha=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
if [ "$name" = dev ]; then
    v=dev
elif [ -n "$name" ]; then
    v="$name ($sha)"
else
    v=$(git describe --tags --always 2>/dev/null || echo "$sha")
fi
case "$v" in *[\"\\\|]*) echo "version.sh: not a build's name: $v" >&2; exit 2 ;; esac
sed -i.bak "s|^const VERSION: String = \".*\";\$|const VERSION: String = \"$v\";|" core/cli.hl
rm -f core/cli.hl.bak
grep -q "^const VERSION: String = \"$v\";\$" core/cli.hl || { echo "version.sh: core/cli.hl has no VERSION line to stamp" >&2; exit 2; }
echo "$v"
