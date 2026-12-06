#!/bin/bash
# Read-only Gatekeeper acceptance check for the exact macOS download.
set -euo pipefail
if [[ $# != 1 || ! -f "$1" ]]; then
    echo "usage: $0 /path/to/Oreja-version.dmg" >&2
    exit 2
fi
DMG="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
require_developer_id() {
    local info
    codesign --verify --strict "$1"
    info="$(codesign --display --verbose=4 "$1" 2>&1)"
    if ! grep -q '^Authority=Developer ID Application:' <<<"$info" ||
       ! grep -Eq '^TeamIdentifier=[A-Z0-9]{10}$' <<<"$info"; then
        echo "Refusing a download without Developer ID Application signing: $1" >&2
        return 1
    fi
}
require_developer_id "$DMG"
xcrun stapler validate "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
MOUNT="$(mktemp -d "${TMPDIR:-/tmp}/oreja-release-check.XXXXXX")"
attached=0
cleanup() {
    if [[ $attached == 1 ]]; then
        hdiutil detach "$MOUNT" >/dev/null || return
    fi
    rmdir "$MOUNT" 2>/dev/null || true
}
trap cleanup EXIT
hdiutil attach "$DMG" -readonly -nobrowse -mountpoint "$MOUNT" >/dev/null
attached=1
APP="$MOUNT/Oreja.app"
require_developer_id "$APP"
codesign --verify --deep --strict "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"
echo "Verified Developer ID and Gatekeeper acceptance for the disk image and bundled app."
shasum -a 256 "$DMG"
