#!/usr/bin/env bash
# Gather only what the app needs into site/ (or the folder given), ready to be served (OML0065).
# Run `release` in the devenv shell. The store script comes from `glue-build`.
set -euo pipefail
cd "$(dirname "$0")"
root=$PWD
out=${1:-site}

duckdb=glue/node_modules/@duckdb/duckdb-wasm/dist
store=glue/dist/store.bundle.js

if [ ! -f "$store" ] || [ -n "$(find glue/src -type f -newer "$store")" ]; then
  echo "The store script is missing or old: run glue-build first." >&2
  exit 1
fi

rm -rf "$out"
mkdir -p "$out/dist" "$out/glue/dist" "$out/$duckdb" "$out/vendor/ophelias-flowers"
elm make src/Main.elm --optimize --output="$out/dist/elm.js"
cp app.css folder.js "$out/"
cp -R fonts "$out/"
cp vendor/ophelias-flowers/flowers.css "$out/vendor/ophelias-flowers/"
cp "$store" "$out/glue/dist/"
cp "$duckdb"/duckdb-{mvp,eh}.wasm "$duckdb"/duckdb-browser-{mvp,eh}.worker.js "$out/$duckdb/"

# The page as it is, without the script that reloads it after a rebuild.
sed '/<!-- dev-reload -->/,/<!-- \/dev-reload -->/d' index.html > "$out/index.html"
if grep -q "dev-reload\|method: \"HEAD\"" "$out/index.html"; then
  echo "The reload script is still in site/index.html." >&2
  exit 1
fi

# The list of what a device keeps, so the app opens without the Mac. Old browsers
# use the other engine (mvp), which is not kept.
files=$(cd "$out" && find . -type f ! -name 'duckdb-*mvp*' ! -name '*.md' ! -name '*.txt' ! -name index.html | sed 's#^\./##' | LC_ALL=C sort)
version=$(cd "$out" && { cat index.html $files; cat "$root/sw-template.js"; } | shasum | cut -c1-12)
list=$(printf '"./", '; printf '"%s", ' $files)
sed -e "s/__VERSION__/$version/" -e "s#__FILES__#[${list%, }]#" sw-template.js > "$out/sw.js"

# Packed copies of the large files, for the garden server to send instead.
find "$out" -type f \( -name '*.wasm' -o -name '*.js' -o -name '*.css' \) -exec gzip -9 -k {} +

echo "$out/ is ready: $(du -sh "$out" | cut -f1)"
