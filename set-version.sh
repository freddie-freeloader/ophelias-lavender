#!/usr/bin/env bash
# Write a new version everywhere it is kept: ./set-version.sh 0.42.15
# The changelog and the commit are yours to write (see CONTRIBUTING.md).
set -euo pipefail
cd "$(dirname "$0")"

new=${1:-}
[[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Which version? Like ./set-version.sh 0.42.15" >&2; exit 1; }
old=$(sed -n 's/^ *"version": "\(.*\)",*$/\1/p' glue/package.json)

# file, the text around the version (@), and how many times it stands there
places=(
  'README.md|Version @ |1'
  'docs/handbook.typ|Version @]|1'
  'src/FilesRoom.elm|Mental log v@|1'
  'glue/package.json|"version": "@"|1'
  'jmap-stub/Cargo.toml|version = "@"|1'
)

# Look at every place first, so nothing is half changed.
for place in "${places[@]}"; do
  IFS='|' read -r file text times <<< "$place"
  found=$(grep -cF -- "${text/@/$old}" "$file" || true)
  [ "$found" = "$times" ] || { echo "$file: expected \"${text/@/$old}\" $times time(s), found $found" >&2; exit 1; }
done

for place in "${places[@]}"; do
  IFS='|' read -r file text times <<< "$place"
  OLD="${text/@/$old}" NEW="${text/@/$new}" perl -pi -e 's/\Q$ENV{OLD}\E/$ENV{NEW}/' "$file"
done

# The lock files name other packages too, so only the entries of our own are changed.
NEW=$new perl -0pi -e 's/("name": "[^"]*",\n\s*"version": ")[^"]*/$1$ENV{NEW}/g' glue/package-lock.json
NEW=$new perl -0pi -e 's/(name = "jmap-stub"\nversion = ")[^"]*/$1$ENV{NEW}/' jmap-stub/Cargo.lock

echo "Version $old is now $new"
