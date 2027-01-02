#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

swiftc ios/RateUmi/{AppLanguage,Exchange}.swift ios/Tests/main.swift -o "$work/ios-test"
"$work/ios-test" "$@" > "$work/ios"

# Require a result for every ordered pair of currencies over all three periods.
awk 'NF != 5 || $3 !~ /^(7|30|90)$/ || seen[$1,$2,$3]++ { bad=1 }
     END { exit (bad || NR != 161 * 161 * 3) }' "$work/ios"
echo "Checked all 77,763 currency and period combinations."
