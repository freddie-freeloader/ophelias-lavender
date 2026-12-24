#!/usr/bin/env bash
# Every key and command in src/Keys.elm is named in the README (OML0013).
set -euo pipefail
cd "$(dirname "$0")"

names=$(
  sed -n 's/^ *[[,] Entry \[ \(.*\) \] ".*/\1/p' src/Keys.elm | grep -o '"[^"]*"' | tr -d '"'
  sed -n 's/^ *[[,] ( "\(:[a-z]*\).*/\1/p' src/Keys.elm
)
[ -n "$names" ] || { echo "no keys found in src/Keys.elm"; exit 1; }

missing=0
while IFS= read -r name; do
  if ! grep -qF -- "\`$name\`" README.md && ! grep -qF -- "\`$name " README.md; then
    echo "README.md does not name the key: $name"
    missing=1
  fi
done <<< "$names"
[ "$missing" = 0 ] && echo "README names all $(wc -l <<< "$names" | tr -d ' ') keys and commands"
exit "$missing"
