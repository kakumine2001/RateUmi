#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash scripts/check-exchange.sh
export PATH="$HOME/.local/share/x86sim-dev/bin:$PATH"
derived=$(mktemp -d "${TMPDIR:-/tmp}/rateumi-ios.XXXXXXXX")
xcodebuild -quiet -project ios/RateUmi.xcodeproj -scheme RateUmi \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO build
app="$derived/Build/Products/Debug-iphonesimulator/RateUmi.app"
test -x "$app/RateUmi"
echo "Simulator app: $app"
