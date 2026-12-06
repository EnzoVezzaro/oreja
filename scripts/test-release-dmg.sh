#!/bin/bash
# Offline negative controls for the macOS distribution gate.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d "${TMPDIR:-/tmp}/oreja-release-tests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
expect_failure() {
    local expected="$1"
    shift
    if "$@" >"$WORK/diagnostic" 2>&1; then
        echo "Expected refusal: $*" >&2
        exit 1
    fi
    grep -F "$expected" "$WORK/diagnostic" >/dev/null
    echo "PASS: $expected"
}
export OREJA_SIGN_IDENTITY='' OREJA_NOTARY_PROFILE=''
expect_failure 'must name a Developer ID Application' ./scripts/release-dmg.sh 0.0.0
export OREJA_SIGN_IDENTITY='Developer ID Application: Not A Real Test Identity (0000000000)'
expect_failure 'Set OREJA_NOTARY_PROFILE' ./scripts/release-dmg.sh 0.0.0
export OREJA_NOTARY_PROFILE='test-do-not-submit'
expect_failure 'private key are not available' ./scripts/release-dmg.sh 0.0.0
mkdir "$WORK/payload"
printf 'unsigned test fixture\n' > "$WORK/payload/test.txt"
hdiutil create -srcfolder "$WORK/payload" -format UDZO "$WORK/unsigned.dmg" >/dev/null
expect_failure 'code object is not signed' ./scripts/verify-release-dmg.sh "$WORK/unsigned.dmg"
