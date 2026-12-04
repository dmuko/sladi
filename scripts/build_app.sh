#!/bin/bash
# Rakentaa dist/Sladi.app. UNIVERSAL=1 tekee arm64+x86_64 -binäärin.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    swift build -c release --arch arm64 --arch x86_64
    BIN=".build/apple/Products/Release/Sladi"
else
    swift build -c release
    BIN=".build/release/Sladi"
fi

APP="dist/Sladi.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Sladi"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ikoni piirretään pelin omalla koodilla
TMP="$(mktemp -d)"
"$BIN" --icon "$TMP/icon.png"
ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$TMP"

codesign --force --deep --sign - "$APP"
echo "Valmis: $APP"
