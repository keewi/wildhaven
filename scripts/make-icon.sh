#!/bin/zsh
# Renders the app icon from the game's sprites and packs Assets/AppIcon.icns.
# Run it again after changing the icon design in Sources/IconTool/main.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
swift run -c release IconTool "$TMP" portrait
SET="$TMP/AppIcon.iconset"
mkdir -p "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/portrait.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$TMP/portrait.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
mkdir -p Assets
iconutil -c icns "$SET" -o Assets/AppIcon.icns
cp "$TMP/portrait.png" Assets/AppIcon-1024.png
rm -rf "$TMP"
echo "Wrote Assets/AppIcon.icns"
