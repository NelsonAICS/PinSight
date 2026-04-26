#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="PinSight"
DISPLAY_NAME="贴图识文"
BUNDLE_ID="com.nelson.PinSight"
MIN_SYSTEM_VERSION="14.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
LOGO_SVG="$ROOT_DIR/app-icon.svg"
LOGO_PNG="$ROOT_DIR/logo_new.png"
GENERATED_LOGO_PNG="$DIST_DIR/$APP_NAME-icon-source.png"
ICON_GENERATOR="$ROOT_DIR/script/generate_app_icon.py"
ICON_NAME="$APP_NAME"
ICONSET_DIR="$DIST_DIR/$ICON_NAME.iconset"
ICON_FILE="$APP_RESOURCES/$ICON_NAME.icns"

pkill -x "$APP_NAME" >/dev/null 2>&1 || true

swift build --product "$APP_NAME"
BUILD_BINARY="$(swift build --product "$APP_NAME" --show-bin-path)/$APP_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

if [[ -f "$ICON_GENERATOR" ]] && command -v python3 >/dev/null 2>&1; then
  python3 "$ICON_GENERATOR" "$GENERATED_LOGO_PNG"
  LOGO_SOURCE="$GENERATED_LOGO_PNG"
elif [[ -f "$LOGO_SVG" ]]; then
  if command -v qlmanage >/dev/null 2>&1; then
    QUICKLOOK_LOGO="$DIST_DIR/$(basename "$LOGO_SVG").png"
    rm -f "$QUICKLOOK_LOGO" "$GENERATED_LOGO_PNG"
    qlmanage -t -s 1024 -o "$DIST_DIR" "$LOGO_SVG" >/dev/null 2>&1
    cp "$QUICKLOOK_LOGO" "$GENERATED_LOGO_PNG"
    rm -f "$QUICKLOOK_LOGO"
    LOGO_SOURCE="$GENERATED_LOGO_PNG"
  elif command -v magick >/dev/null 2>&1; then
    magick -background none "$LOGO_SVG" -resize 1024x1024 -colorspace sRGB "$GENERATED_LOGO_PNG"
    LOGO_SOURCE="$GENERATED_LOGO_PNG"
  else
    echo "warning: SVG renderer not found; falling back to $LOGO_PNG" >&2
    LOGO_SOURCE="$LOGO_PNG"
  fi
else
  LOGO_SOURCE="$LOGO_PNG"
fi

if [[ -f "$LOGO_SOURCE" ]]; then
  rm -rf "$ICONSET_DIR"
  mkdir -p "$ICONSET_DIR"

  sips -z 16 16 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
  sips -z 32 32 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
  sips -z 32 32 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
  sips -z 64 64 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
  sips -z 128 128 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
  sips -z 256 256 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
  sips -z 256 256 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
  sips -z 512 512 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
  sips -z 512 512 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
  sips -z 1024 1024 "$LOGO_SOURCE" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null

  iconutil -c icns "$ICONSET_DIR" -o "$ICON_FILE"
  rm -rf "$ICONSET_DIR"
else
  echo "warning: logo not found; app icon will not be bundled" >&2
fi

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleIconFile</key>
  <string>$ICON_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$DISPLAY_NAME</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac
