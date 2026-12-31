#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/share/x86sim-dev/bin:$HOME/.local/bin:$PATH"
bash scripts/check-exchange.sh
derived=$(mktemp -d "${TMPDIR:-/tmp}/rateumi-ios.XXXXXXXX")
xcodebuild -quiet -project ios/RateUmi.xcodeproj -scheme RateUmi \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO build
app="$derived/Build/Products/Debug-iphonesimulator/RateUmi.app"
test -x "$app/RateUmi"
echo "Simulator app: $app"
