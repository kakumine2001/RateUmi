#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

check_ios() {
  swiftc ios/RateUmi/Exchange.swift ios/Tests/main.swift -o "$work/ios-test"
  "$work/ios-test" > "$work/ios"
}

check_android() {
  local jar="${JSON_JAR:-$work/json.jar}"
  if [[ -z ${JSON_JAR:-} ]]; then
    curl --fail --silent --show-error --retry 3 -o "$jar" \
      https://repo.maven.apache.org/maven2/org/json/json/20240303/json-20240303.jar
  fi
  local digest=3cf6cd6892e32e2b4c1c39e0f52f5248a2f5b37646fdfbb79a66b46b618414ed
  if [[ $(openssl dgst -sha256 < "$jar" | awk '{print $NF}') != "$digest" ]]; then
    echo "Unexpected SHA-256 for org.json:json:20240303" >&2
    exit 1
  fi
  javac --release 17 -encoding UTF-8 -d "$work" -cp "$jar" \
    android/app/src/main/java/dev/kakumine/rateumi/Exchange.java android/tests/ExchangeTest.java
  java -ea -cp "$work:$jar" dev.kakumine.rateumi.ExchangeTest > "$work/android"
}

case "${1:-}" in
  ios) check_ios ;;
  android) check_android ;;
  parity)
    check_ios
    check_android
    diff -u "$work/ios" "$work/android"
    # Require a result for every ordered pair of currencies over all three periods.
    awk 'NF != 5 || $3 !~ /^(7|30|90)$/ || seen[$1,$2,$3]++ { bad=1 }
         END { exit (bad || NR != 1728) }' "$work/ios"
    echo "All 1,728 currency and period combinations match."
    ;;
  *) echo "Usage: bash scripts/check-exchange.sh {ios|android|parity}" >&2; exit 2 ;;
esac
