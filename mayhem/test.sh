#!/usr/bin/env bash
# mayhem/test.sh — runs Easy3D's own non-desktop unit tests (util/core/fileio/kdtree/algo) (built by mayhem/build.sh with
# normal flags). Each test asserts values (round-trips, malformed-input rejection, geometry and math
# results) and prints "PASS: <name>" only when every assertion held; a test counts as passed only if
# it exits 0 AND prints that line.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SRC:=/mayhem}"
cd "$SRC"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

BIN="$SRC/mayhem/build/tests"
passed=0 failed=0
# One ctest entry per line: <tests/ path without .cpp> [the test case it selects, as upstream passes it].
while read -r t arg; do
  [ -n "$t" ] || continue
  exe="$BIN/${t//\//_}"
  name="$t${arg:+ $arg}"
  if [ ! -x "$exe" ]; then
    echo "MISSING: $exe (mayhem/build.sh should have built it)" >&2
    failed=$((failed + 1)); continue
  fi
  work=$(mktemp -d "${TMPDIR:-/tmp}/easy3d-test.XXXXXX")
  out=$(cd "$work" && timeout 300 "$exe" ${arg:+"$arg"} 2>&1 </dev/null); rc=$?
  rm -rf "$work"
  # Passed = exit 0 and the success line the test prints ("PASS: ..." from tests/test.h, or the
  # "... passed" line of render_settings_test/drawable_contract_test). viewer/api_smoke is upstream's
  # compile smoke test (its main only returns 0), so for it the exit code is the whole result.
  if [ $rc -eq 0 ] && { [ "$t" = viewer/api_smoke/main ] || grep -qE '^PASS: |^[a-z ]+ passed$' <<<"$out"; }; then
    echo "ok   $name"; passed=$((passed + 1))
  else
    echo "FAIL $name (exit $rc)"; tail -n 20 <<<"$out"; failed=$((failed + 1))
  fi
done < "$SRC/mayhem/unit_tests.txt"
emit_ctrf "easy3d-unit-tests" "$passed" "$failed"
