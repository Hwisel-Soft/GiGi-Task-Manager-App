#!/bin/bash
# Runs every GiGi test. About 5 minutes. Prints one line per suite and ends with PASS or FAIL.
# Needs Xcode with the iOS 26.5 and iOS 27.0 simulators. Never touches real tasks (see README.md).
cd "$(dirname "$0")/.." || exit 1
OUT=${GIGI_TEST_OUT:-$(mktemp -d /tmp/gigi-tests.XXXXXX)}; echo "Logs: $OUT"

sim() { # name, device type, runtime: finds the simulator, or makes it
  local id; id=$(xcrun simctl list devices available | grep -F "    $1 (" | grep -oE '[0-9A-F-]{36}' | head -1)
  [ -n "$id" ] || id=$(xcrun simctl create "$1" "com.apple.CoreSimulator.SimDeviceType.$2" "com.apple.CoreSimulator.SimRuntime.$3")
  echo "$id"
}
SMALL=$(sim "GiGi Test Small" iPhone-SE-3rd-generation iOS-26-5)
LARGE=$(sim "GiGi Test Large" iPhone-17-Pro-Max iOS-26-5)
STORE=$(sim "GiGi Test Store" iPhone-17 iOS-27-0) # The local test store only works on iOS 27 here.
[ -n "$SMALL" ] && [ -n "$LARGE" ] && [ -n "$STORE" ] || { echo "FAIL: a simulator is missing"; exit 1; }

build() { xcodebuild build-for-testing -project GiGi.xcodeproj -scheme "$1" -destination "id=$LARGE" -derivedDataPath "$OUT/$1" > "$OUT/build-$1.log" 2>&1; }
build GiGiTests & a=$!; build GiGiUITests & b=$!
wait $a && wait $b || { grep -hE "error:" "$OUT"/build-*.log | sort -u; echo "FAIL: build"; exit 1; }

run() { # name, scheme, simulator, extra options
  local name=$1 scheme=$2 id=$3; shift 3
  if xcodebuild test-without-building -project GiGi.xcodeproj -scheme "$scheme" -destination "id=$id" -derivedDataPath "$OUT/$scheme" \
      -resultBundlePath "$OUT/$name.xcresult" "$@" > "$OUT/$name.log" 2>&1
  then echo "ok    $name: $(grep -cE "Test Case.*passed" "$OUT/$name.log") passed"
  else echo "FAIL  $name"; grep -E "error: -|Test Case.*failed" "$OUT/$name.log" | cut -c1-300 | sort -u; return 1; fi
}
fail=0
run logic     GiGiTests   "$LARGE" -skip-testing:GiGiTests/PurchaseTests & p1=$!
run purchases GiGiTests   "$STORE" -only-testing:GiGiTests/PurchaseTests & p2=$!
wait $p1 || fail=1; wait $p2 || fail=1
run paths     GiGiUITests "$LARGE" -only-testing:GiGiUITests/MainPathTests & p1=$!
run screens   GiGiUITests "$SMALL" -only-testing:GiGiUITests/ScreenTests & p2=$!
wait $p1 || fail=1; wait $p2 || fail=1
[ $fail = 0 ] && echo PASS || echo FAIL
exit $fail
