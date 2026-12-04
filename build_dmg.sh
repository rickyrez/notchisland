#!/bin/bash
# Jalankan di Mac (butuh Xcode atau Command Line Tools):  ./build_dmg.sh
# Opsi universal (Intel + Apple Silicon): UNIVERSAL=1 ./build_dmg.sh
set -euo pipefail
cd "$(dirname "$0")"
APP="NotchIsland"
ARCHS=""
[ "${UNIVERSAL:-0}" = "1" ] && ARCHS="--arch arm64 --arch x86_64"

echo "==> Compile (release)"
swift build -c release $ARCHS
BIN="$(swift build -c release $ARCHS --show-bin-path)/$APP"

echo "==> Membuat $APP.app"
rm -rf build && mkdir -p "build/$APP.app/Contents/MacOS" "build/$APP.app/Contents/Resources"
cp "$BIN" "build/$APP.app/Contents/MacOS/$APP"
cp "Resources/$APP.icns" "build/$APP.app/Contents/Resources/$APP.icns"
cat > "build/$APP.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$APP</string>
  <key>CFBundleDisplayName</key><string>$APP</string>
  <key>CFBundleIdentifier</key><string>com.pribadi.$APP</string>
  <key>CFBundleExecutable</key><string>$APP</string>
  <key>CFBundleIconFile</key><string>$APP</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Untuk membaca dan mengontrol musik di Spotify, Apple Music, Safari, Chrome, dan Dia, serta berpindah ke tab-nya.</string>
  <key>NSCameraUsageDescription</key><string>Untuk menampilkan cermin kamera di notch (hanya saat tab Cermin dibuka).</string>
  <key>NSBluetoothAlwaysUsageDescription</key><string>Untuk mendeteksi AirPods saat terhubung dan menampilkan baterainya.</string>
  <key>NSCalendarsUsageDescription</key><string>Untuk menampilkan acara kalender berikutnya.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Untuk menampilkan acara kalender berikutnya.</string>
</dict></plist>
PLIST

echo "==> Screen saver Standby (liquid glass)"
SAVER_OK=0
if UNIVERSAL="${UNIVERSAL:-0}" ./build_saver.sh; then
  cp -R "build/NotchIslandStandby.saver" "build/$APP.app/Contents/Resources/"
  SAVER_OK=1
else
  echo "!! Screen saver gagal dibuat, lanjut tanpa saver (aplikasi tetap jadi)."
fi

echo "==> Code sign (ad-hoc)"
# Designated requirement berbasis bundle ID: izin Aksesibilitas/Automation tetap berlaku
# setelah build ulang (tanpa ini macOS menganggap tiap build sebagai aplikasi baru).
codesign --force --deep --sign - --identifier "com.pribadi.$APP" \
  -r="designated => identifier \"com.pribadi.$APP\"" "build/$APP.app"

echo "==> Membuat DMG"
mkdir -p build/dmgroot
cp -R "build/$APP.app" build/dmgroot/
[ "$SAVER_OK" = "1" ] && cp -R "build/NotchIslandStandby.saver" build/dmgroot/ || true
ln -s /Applications build/dmgroot/Applications
hdiutil create -volname "$APP" -srcfolder build/dmgroot -ov -format UDZO "build/$APP.dmg"
echo "Selesai: $(pwd)/build/$APP.dmg"
