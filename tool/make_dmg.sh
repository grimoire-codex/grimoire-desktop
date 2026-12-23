#!/bin/bash
# Packs the built Grimoire.app into a disk image:
#   flutter build macos --release && tool/make_dmg.sh dist/grimoire.dmg
#
# With SIGN_IDENTITY set to a "Developer ID Application" certificate in the
# keychain, the app is signed with it, ready to notarize. Without, it keeps the
# ad-hoc signature the build gave it, and macOS asks before first opening it.
set -euo pipefail

out=${1:?Usage: tool/make_dmg.sh <file.dmg>}
cd "$(dirname "$0")/.."
app=build/macos/Build/Products/Release/Grimoire.app
[ -d "$app" ] || { echo "No $app: run 'flutter build macos --release' first." >&2; exit 1; }

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R "$app" "$stage/"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  # Inside out: everything the app contains, then the app.
  find "$stage/Grimoire.app/Contents" \( -name '*.dylib' -o -name '*.framework' \) -print0 |
    while IFS= read -r -d '' item; do
      codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$item"
    done
  codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" \
    --entitlements macos/Runner/Release.entitlements "$stage/Grimoire.app"
fi
codesign --verify --deep --strict "$stage/Grimoire.app"

ln -s /Applications "$stage/Applications"
mkdir -p "$(dirname "$out")"
hdiutil create -quiet -volname Grimoire -srcfolder "$stage" -format UDZO -ov "$out"
if [ -n "${SIGN_IDENTITY:-}" ]; then codesign --timestamp --sign "$SIGN_IDENTITY" "$out"; fi
echo "$out"
