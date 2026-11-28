#!/bin/bash
# Builds Synco.app into mac/build/. Usage: ./build.sh [--install] [--run]
#   --install  copy the app to /Applications (recommended: keeps permissions stable)
#   --run      launch it afterwards
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Synco.app"
echo "▸ Compiling (release)…"
swift build -c release --arch arm64 --arch x86_64 2>&1 | grep -vE "ld: warning: search path" || true
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Synco"
[ -f "$BIN" ] || { echo "Build failed"; exit 1; }

echo "▸ Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Synco"
cp Support/Info.plist "$APP/Contents/Info.plist"
# iPhone / iPad web app, served by the Mac app on port 47391
cp -R Web "$APP/Contents/Resources/web"

# App icon, in-app logo and menu-bar icon (made from ../assets/icon.png)
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Support/Logo.png Support/Tray.png "$APP/Contents/Resources/"

echo "▸ Signing (ad-hoc)"
codesign --force --deep --sign - --identifier com.synco.mac "$APP"

for arg in "$@"; do
  if [ "$arg" == "--install" ]; then
    echo "▸ Installing to /Applications"
    pkill -x Synco 2>/dev/null || true
    rm -rf /Applications/Synco.app
    cp -R "$APP" /Applications/
    APP="/Applications/Synco.app"
  fi
done

for arg in "$@"; do
  if [ "$arg" == "--run" ]; then
    pkill -x Synco 2>/dev/null || true
    open "$APP"
  fi
done

echo "✓ Done: $APP"
