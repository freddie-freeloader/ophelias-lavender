#!/usr/bin/env bash
# Every module in src/ has its place in the map in CONTRIBUTING.md.
set -euo pipefail
cd "$(dirname "$0")"

missing=0
for file in src/*.elm; do
  name=$(basename "$file" .elm)
  if ! grep -q "^|.*\`$name\`.*|.*|" CONTRIBUTING.md; then
    echo "CONTRIBUTING.md does not name the module: $name"
    missing=1
  fi
done
[ "$missing" = 0 ] && echo "CONTRIBUTING.md names every module"
exit "$missing"
