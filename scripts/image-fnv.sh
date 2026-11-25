#!/bin/bash
# image-fnv.sh FILE: FILE's FNV-1a (64 bits, hex), to compare with the loader's "oem ramdisk fnv" after the system image
# has been sent (run-darwin-live.sh, run-darwin.sh, beta/install.sh): a 2.6 GB download is not checked on its way and now
# and then arrives damaged. Kept in FILE.fnv with FILE's size and time, and worked out again (3 s) when FILE changes; the
# worker, fnv64.c, is compiled once with cc into the temporary directory.
set -e
F=$1
[ -f "$F" ] || { echo "image-fnv.sh: no such file: $F" >&2; exit 1; }
stamp="$(stat -f %z "$F") $(stat -f %m "$F")"
if [ -f "$F.fnv" ] && [ "$(cut -d' ' -f1,2 "$F.fnv")" = "$stamp" ]; then
	cut -d' ' -f3 "$F.fnv"
	exit 0
fi
SRC="$(cd "$(dirname "$0")" && pwd)/fnv64.c"
TOOL=${TMPDIR:-/tmp}/hakios-fnv64-$(id -u)
[ -x "$TOOL" ] && [ "$TOOL" -nt "$SRC" ] || cc -O2 -o "$TOOL" "$SRC"
h=$("$TOOL" "$F")
echo "$stamp $h" > "$F.fnv"
echo "$h"
