#!/bin/sh
# Evaluate every ```calcmark block in CALCMARK-AGENT.md and every file in
# examples/ with `cm --strict`. Fails if any line errors or silently falls
# back to prose, so the skill never teaches a pattern that does not work.
#
# Usage: ./scripts/check-examples.sh [path-to-cm]
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CM=${1:-cm}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Split the calcmark fences into numbered files.
awk -v dir="$WORK" '
  /^```calcmark/ { n++; file = sprintf("%s/block-%02d.cm", dir, n); inblock = 1; next }
  /^```/ && inblock { inblock = 0; close(file); next }
  inblock { print > file }
' "$ROOT/CALCMARK-AGENT.md"

failed=0
for f in "$WORK"/block-*.cm "$ROOT"/examples/*.cm; do
  if "$CM" eval "$f" --strict --format json > /dev/null 2> "$WORK/err"; then
    echo "OK: $f"
  else
    echo "FAIL: $f"
    sed 's/^/  /' "$WORK/err"
    sed 's/^/  | /' "$f"
    failed=1
  fi
done

exit $failed
