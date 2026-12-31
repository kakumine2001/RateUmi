#!/usr/bin/env bash
# Opt in only. The regular PR checks use local fixtures.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc ios/RateUmi/Exchange.swift ios/RateUmi/DelayedRates.swift ios/Tests/LiveRates.swift -o "$work/live"
"$work/live" "$work"
