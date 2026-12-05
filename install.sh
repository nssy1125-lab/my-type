#!/bin/bash
# Builds MY TYPE and puts it in Applications.
set -e
cd "$(dirname "$0")"
if pgrep -xq "MY TYPE"; then echo "MY TYPE 还开着：先在选单列的图标按「结束 MY TYPE」，再跑一次。"; exit 1; fi
[ "$(uname -m)" = arm64 ] || { echo "MY TYPE 要 Apple 芯片的 Mac（M1 或更新）。"; exit 1; }
command -v swift >/dev/null || { echo "还没有 Swift：先跑 xcode-select --install，装好再跑一次。"; exit 1; }
command -v uv >/dev/null || [ -x "$HOME/.local/bin/uv" ] || echo "提醒：还没有 uv，听写会开不了。先跑 brew install uv。"
echo "1/2 建 App"
swift build -c release 2>&1 | grep -E "error|Compiling|Build complete" || true
[ -f .build/release/MYType ] || { echo "没建起来，看上面的 error。"; exit 1; }
APP="build/MY TYPE.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/MYType "$APP/Contents/MacOS/MY TYPE"
cp Resources/listen.py Resources/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>MY TYPE</string>
<key>CFBundleDisplayName</key><string>MY TYPE</string>
<key>CFBundleExecutable</key><string>MY TYPE</string>
<key>CFBundleIdentifier</key><string>local.mytype</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.2</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSMicrophoneUsageDescription</key><string>按住按键讲话时要用麦克风。声音只在这台 Mac 上转成文字。</string>
</dict></plist>
P
# Signed with the Mac's own "MY TYPE Local" certificate when there is one, so the
# keychain and Accessibility keep recognising the app after every reinstall.
# Without it the app is signed ad hoc and both have to be allowed again.
SIGN=-
security find-certificate -c "MY TYPE Local" >/dev/null 2>&1 && SIGN="MY TYPE Local"
codesign --force --sign "$SIGN" --identifier local.mytype "$APP" >/dev/null
echo "2/2 放进「应用程序」"
rm -rf "/Applications/MY TYPE.app"
cp -R "$APP" "/Applications/"
echo "装好了。到「应用程序」打开 MY TYPE。"
