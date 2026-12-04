#!/bin/bash
# Membuat screen saver "NotchIsland Standby" (butuh Xcode / Command Line Tools).
#   ./build_saver.sh              -> build/NotchIslandStandby.saver
#   UNIVERSAL=1 ./build_saver.sh  -> Intel + Apple Silicon
set -euo pipefail
cd "$(dirname "$0")"
NAME="NotchIslandStandby"
OUT="build/$NAME.saver"
SRC=(Saver/StandbySaverView.swift Sources/NotchIsland/StandbyState.swift Sources/NotchIsland/StandbyView.swift)

rm -rf "$OUT" && mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources" build/saver_tmp

build_arch() {
  swiftc -O -emit-library -Xlinker -bundle -module-name "$NAME" \
    -target "$1-apple-macos13.0" \
    -framework ScreenSaver -framework AppKit -framework SwiftUI \
    "${SRC[@]}" -o "build/saver_tmp/$NAME-$1"
}

if [ "${UNIVERSAL:-0}" = "1" ]; then
  build_arch arm64; build_arch x86_64
  lipo -create build/saver_tmp/$NAME-arm64 build/saver_tmp/$NAME-x86_64 -output "$OUT/Contents/MacOS/$NAME"
else
  ARCH="$(uname -m)"
  build_arch "$ARCH"
  cp "build/saver_tmp/$NAME-$ARCH" "$OUT/Contents/MacOS/$NAME"
fi
rm -rf build/saver_tmp

[ -f Resources/saver_thumbnail.png ]    && cp Resources/saver_thumbnail.png    "$OUT/Contents/Resources/thumbnail.png"
[ -f Resources/saver_thumbnail@2x.png ] && cp Resources/saver_thumbnail@2x.png "$OUT/Contents/Resources/thumbnail@2x.png"

cat > "$OUT/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>com.pribadi.$NAME</string>
  <key>CFBundleName</key><string>NotchIsland Standby</string>
  <key>CFBundlePackageType</key><string>BNDL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSPrincipalClass</key><string>StandbySaverView</string>
</dict></plist>
PLIST

codesign --force --deep --sign - "$OUT"
echo "Selesai: $(pwd)/$OUT"
echo "Pasang: klik dua kali file .saver, lalu pilih 'NotchIsland Standby' di Pengaturan Sistem > Screen Saver."
