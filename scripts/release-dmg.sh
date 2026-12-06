#!/bin/bash
# Prepare a notarized distribution artifact. This script never publishes a release.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
VERSION="${1:-}"
if [[ $# != 1 || ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "usage: $0 X.Y.Z (from a clean checkout)" >&2
    exit 2
fi
if [[ "${OREJA_SIGN_IDENTITY:-}" != 'Developer ID Application: '* ]]; then
    echo "OREJA_SIGN_IDENTITY must name a Developer ID Application certificate; ad-hoc builds are local only." >&2
    exit 2
fi
if [[ -z "${OREJA_NOTARY_PROFILE:-}" ]]; then
    echo "Set OREJA_NOTARY_PROFILE to an Apple notarytool profile already stored in Keychain." >&2
    exit 2
fi
if ! security find-identity -v -p codesigning | grep -Fq "\"$OREJA_SIGN_IDENTITY\""; then
    echo "The Developer ID identity and its private key are not available in the current keychain." >&2
    exit 2
fi
if [[ -n "$(git status --porcelain --untracked-files=normal)" ]]; then
    echo "Release packaging requires a clean checkout." >&2
    exit 2
fi
OUTPUT="$ROOT/build/Oreja-$VERSION.dmg"
if [[ -e "$OUTPUT" || -L "$OUTPUT" ]]; then
    echo "Refusing to replace existing artifact: $OUTPUT" >&2
    exit 2
fi
mkdir -p "$ROOT/build"
WORK="$(mktemp -d "$ROOT/build/.notary.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
notarize() {
    local artifact="$1"
    xcrun notarytool submit "$artifact" --keychain-profile "$OREJA_NOTARY_PROFILE" \
        --wait --output-format json > "$WORK/notary-result.json"
    if [[ "$(/usr/bin/plutil -extract status raw -o - "$WORK/notary-result.json")" != Accepted ]]; then
        echo "Notarization was not accepted. Apple submission ID: $(/usr/bin/plutil -extract id raw -o - "$WORK/notary-result.json")" >&2
        return 1
    fi
}
OREJA_VERSION="$VERSION" ./scripts/build.sh
APP="$ROOT/build/Oreja.app"
codesign --verify --deep --strict "$APP"
ditto -c -k --keepParent "$APP" "$WORK/Oreja.zip"
notarize "$WORK/Oreja.zip"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"
mkdir "$WORK/image"
ditto "$APP" "$WORK/image/Oreja.app"
ln -s /Applications "$WORK/image/Applications"
DMG="$WORK/Oreja-$VERSION.dmg"
hdiutil create -volname "Oreja de Van Gogh" -srcfolder "$WORK/image" -format UDZO "$DMG"
codesign --force --sign "$OREJA_SIGN_IDENTITY" --timestamp "$DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"
./scripts/verify-release-dmg.sh "$DMG"
# Atomic publication to this local filename only, and never overwrite a file.
ln "$DMG" "$OUTPUT"
echo "Ready for manual release: $OUTPUT"
