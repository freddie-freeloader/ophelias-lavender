#!/usr/bin/env bash
# Every browser test, in three lanes side by side. A lane takes the files named here;
# the last one takes all the others, so a new file is never left out.
set -uo pipefail
cd "$(dirname "$0")"

lanes=("jmap mail" "together offline thread menu links due mailbox")
rest=""
for file in *.spec.js; do
  name=${file%.spec.js}
  [[ " ${lanes[*]} " == *" $name "* ]] || rest="$rest $name"
done
lanes+=("$rest")

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
pids=()
for n in "${!lanes[@]}"; do
  files=()
  for name in ${lanes[$n]}; do files+=("/$name.spec.js"); done
  E2E_LANE=$n playwright test "${files[@]}" --output="test-results/lane-$n" > "$logs/$n" 2>&1 &
  pids+=($!)
done

failed=0
for n in "${!pids[@]}"; do
  wait "${pids[$n]}" || failed=1
  cat "$logs/$n"
done
exit "$failed"
