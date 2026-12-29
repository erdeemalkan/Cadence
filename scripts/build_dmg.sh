#!/bin/zsh
set -eu

SCRIPT_DIR="${0:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"
STAGE="/tmp/Cadence_v1_0_Build"
DMG_STAGE="$STAGE/dmg_stage"
ICONSET="$STAGE/Cadence.iconset"
DIST_DIR="$REPO_ROOT/dist"
APP_OUT="$DMG_STAGE/Cadence.app"

rm -rf "$STAGE" "$DIST_DIR"
mkdir -p "$APP_OUT/Contents/MacOS" "$APP_OUT/Contents/Resources" "$ICONSET" "$DIST_DIR"

cat > "$STAGE/make_logo.swift" <<'SWIFT'
import AppKit
let size = NSSize(width: 1024, height: 1024)
let img = NSImage(size: size)
img.lockFocus()
let bgPath = NSBezierPath(roundedRect: NSRect(x: 64, y: 64, width: 896, height: 896), xRadius: 220, yRadius: 220)
NSColor(calibratedRed: 0.06, green: 0.16, blue: 0.12, alpha: 1.0).setFill()
bgPath.fill()
NSColor(calibratedRed: 0.48, green: 0.88, blue: 0.68, alpha: 1.0).setStroke()
bgPath.lineWidth = 20
bgPath.stroke()
for (x, y, h) in [(CGFloat(250), CGFloat(320), CGFloat(384)), (390, 220, 584), (530, 290, 444), (670, 190, 644)] {
    let p = NSBezierPath(roundedRect: NSRect(x: x - 42, y: y, width: 84, height: h), xRadius: 42, yRadius: 42)
    NSColor(calibratedRed: 0.48, green: 0.88, blue: 0.68, alpha: 1.0).setFill()
    p.fill()
}
img.unlockFocus()
if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
    try? png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
SWIFT

if [ ! -f "$REPO_ROOT/src/images/logo.png" ]; then
  swift "$STAGE/make_logo.swift" "$REPO_ROOT/src/images/logo.png" >/dev/null 2>&1 || true
fi

if [ -f "$REPO_ROOT/src/images/logo.png" ]; then
  for px in 16 32 128 256 512; do
    sips -z "$px" "$px" "$REPO_ROOT/src/images/logo.png" --out "$ICONSET/icon_${px}x${px}.png" >/dev/null 2>&1
    px2=$((px * 2))
    sips -z "$px2" "$px2" "$REPO_ROOT/src/images/logo.png" --out "$ICONSET/icon_${px}x${px}@2x.png" >/dev/null 2>&1
  done
  iconutil -c icns "$ICONSET" -o "$REPO_ROOT/src/images/Cadence.icns" >/dev/null 2>&1 || true
fi

swiftc -O -framework SwiftUI -framework AppKit -framework UniformTypeIdentifiers \
  "$REPO_ROOT/src/swift/CadenceApp.swift" \
  -o "$APP_OUT/Contents/MacOS/Cadence"

cp "$REPO_ROOT/src/python/cadence_core.py" "$APP_OUT/Contents/Resources/cadence_core.py"
cp "$REPO_ROOT/src/python/cadence_engine.py" "$APP_OUT/Contents/Resources/cadence_engine.py"
[ -f "$REPO_ROOT/src/images/logo.png" ] && cp "$REPO_ROOT/src/images/logo.png" "$APP_OUT/Contents/Resources/logo.png"
[ -f "$REPO_ROOT/src/images/Cadence.icns" ] && cp "$REPO_ROOT/src/images/Cadence.icns" "$APP_OUT/Contents/Resources/Cadence.icns"

cat > "$APP_OUT/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Cadence</string>
  <key>CFBundleDisplayName</key><string>Cadence</string>
  <key>CFBundleIdentifier</key><string>com.cadence.app</string>
  <key>CFBundleVersion</key><string>1.0</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleExecutable</key><string>Cadence</string>
  <key>CFBundleIconFile</key><string>Cadence</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

xattr -cr "$APP_OUT" >/dev/null 2>&1 || true
codesign --force --deep --sign - "$APP_OUT" >/dev/null 2>&1

ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname "Cadence" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DIST_DIR/Cadence.dmg" >/dev/null 2>&1
rm -rf "$STAGE"
echo "BUILT: $DIST_DIR/Cadence.dmg"
