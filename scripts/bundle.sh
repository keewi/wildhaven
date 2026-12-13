#!/bin/zsh
# Builds a release binary and wraps it in build/Wildhaven.app
set -euo pipefail
cd "$(dirname "$0")/.."
# UNIVERSAL=1 builds for both Apple silicon and Intel (used for GitHub releases).
ARCHS=()
[[ "${UNIVERSAL:-0}" == 1 ]] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c release --product Wildhaven "${ARCHS[@]}"
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)/Wildhaven"
APP=build/Wildhaven.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Wildhaven"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # made by scripts/make-icon.sh
# Supplied art that replaces painted sprites (see `swift run ArtTool`); missing files keep the painted look.
if [[ -d Assets/Art ]]; then cp -R Assets/Art "$APP/Contents/Resources/Art"; fi
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Wildhaven</string>
  <key>CFBundleDisplayName</key><string>Wildhaven</string>
  <key>CFBundleIdentifier</key><string>app.wildhaven.game</string>
  <key>CFBundleExecutable</key><string>Wildhaven</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.simulation-games</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"
