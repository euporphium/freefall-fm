#!/bin/bash
# Builds "dist/Freefall FM.app" from a clean checkout.
#   CODESIGN_IDENTITY="Apple Development: ..." Scripts/build-app.sh   # optional
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product FreefallFM
binary="$(swift build -c release --show-bin-path)/FreefallFM"

app="dist/Freefall FM.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/FreefallFM"
cp Resources/Info.plist "$app/Contents/Info.plist"

# A stable signing identity keeps Keychain access working across rebuilds.
# Without one, sign ad hoc (macOS may ask again for the stored API key).
identity="${CODESIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identity="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')"
fi
codesign --force --sign "${identity:--}" "$app"

echo "Built $app (signed: ${identity:-ad hoc})"
