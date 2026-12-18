#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

ARCH="$(uname -m)"
VERSION="1.0.0"
MIHOMO_VERSION="${MIHOMO_VERSION:-v1.19.35}"
BUILD_DMG=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch)
      ARCH="$2"
      shift 2
      ;;
    --version)
      VERSION="${2#v}"
      shift 2
      ;;
    --mihomo-version)
      MIHOMO_VERSION="$2"
      shift 2
      ;;
    --dmg)
      BUILD_DMG=1
      shift
      ;;
    *)
      echo "Unknown option: $1" >&2
      echo "Usage: $0 [--arch arm64|x86_64] [--version 1.0.0] [--mihomo-version v1.19.35] [--dmg]" >&2
      exit 1
      ;;
  esac
done

case "$ARCH" in
  arm64|aarch64)
    SWIFT_ARCH="arm64"
    MIHOMO_ASSET="mihomo-darwin-arm64-${MIHOMO_VERSION}.gz"
    ;;
  x86_64|amd64)
    SWIFT_ARCH="x86_64"
    MIHOMO_ASSET="mihomo-darwin-amd64-${MIHOMO_VERSION}.gz"
    ;;
  *)
    echo "Unsupported architecture: $ARCH (expected arm64 or x86_64)" >&2
    exit 1
    ;;
esac

APP_DIR="$ROOT_DIR/dist/hiclash.app"
CONTENTS="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"
MIHOMO_BIN="$ROOT_DIR/macos/bin/mihomo-${SWIFT_ARCH}"

if [[ ! -x "$MIHOMO_BIN" ]]; then
  echo "==> Downloading official Mihomo ${MIHOMO_VERSION} (${SWIFT_ARCH})..."
  mkdir -p "$ROOT_DIR/macos/bin"
  URL="https://github.com/MetaCubeX/mihomo/releases/download/${MIHOMO_VERSION}/${MIHOMO_ASSET}"
  curl -fSL --retry 3 --max-time 120 "$URL" -o "${MIHOMO_BIN}.gz"
  gunzip -f "${MIHOMO_BIN}.gz"
  chmod 755 "$MIHOMO_BIN"
fi

GEODATA_DIR="$ROOT_DIR/macos/bin/geodata"
mkdir -p "$GEODATA_DIR"
ensure_geodata() {
  local local_name="$1"
  local remote_name="$2"
  local dst="$GEODATA_DIR/$local_name"
  local sz=0
  if [[ -f "$dst" ]]; then
    sz=$(stat -f%z "$dst" 2>/dev/null || echo 0)
  fi
  if (( sz < 1000000 )); then
    echo "==> Downloading MetaCubeX ${remote_name}..."
    local url="https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest/${remote_name}"
    curl -fSL --retry 3 --max-time 120 "$url" -o "${dst}.tmp"
    mv -f "${dst}.tmp" "$dst"
  fi
}
ensure_geodata "geoip.metadb" "geoip.metadb"
ensure_geodata "GeoSite.dat" "geosite.dat"

echo "==> [1/4] Preparing hiclash.app bundle structure (${SWIFT_ARCH}, v${VERSION})..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"

echo "==> [2/4] Compiling pure native SwiftUI + AppKit app (${SWIFT_ARCH})..."
SDK_PATH="$(xcrun --show-sdk-path)"
swiftc \
  -O \
  -whole-module-optimization \
  -sdk "$SDK_PATH" \
  -target "${SWIFT_ARCH}-apple-macosx13.0" \
  -Xlinker -dead_strip \
  "$ROOT_DIR"/macos/Sources/*.swift \
  -framework AppKit \
  -framework SwiftUI \
  -framework Network \
  -framework Security \
  -o "$MACOS_DIR/hiclash"

strip "$MACOS_DIR/hiclash"

echo "==> [3/4] Embedding Mihomo core, geodata, TUN helper, macOS AppIcon.icns & menu bar icons..."
cp "$MIHOMO_BIN" "$RES_DIR/mihomo"
chmod 755 "$RES_DIR/mihomo"
cp "$GEODATA_DIR/geoip.metadb" "$RES_DIR/geoip.metadb"
cp "$GEODATA_DIR/GeoSite.dat" "$RES_DIR/GeoSite.dat"

clang \
  -O2 \
  -Wall -Wextra -Werror \
  -arch "${SWIFT_ARCH}" \
  -mmacosx-version-min=13.0 \
  "$ROOT_DIR/macos/Helper/hiclash-helper.c" \
  -o "$RES_DIR/hiclash-helper"
strip "$RES_DIR/hiclash-helper"
chmod 755 "$RES_DIR/hiclash-helper"

swift -e '
import AppKit
import Foundation

let root = CommandLine.arguments[1]
let resDir = CommandLine.arguments[2]
let iconSrc = NSImage(contentsOfFile: "\(root)/assets/icon-macos.png")!
let brandSrc = NSImage(contentsOfFile: "\(root)/assets/icon.png")!

func saveResized(_ src: NSImage, px: Int, to path: String) throws {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    src.draw(in: NSRect(x: 0, y: 0, width: px, height: px), from: .zero, operation: .copy, fraction: 1.0)
    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: path))
}

try saveResized(brandSrc, px: 128, to: "\(resDir)/brand-icon.png")

let iconset = "\(NSTemporaryDirectory())hiclash_\(ProcessInfo.processInfo.processIdentifier).iconset"
try FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]
for (name, px) in entries {
    try saveResized(iconSrc, px: px, to: "\(iconset)/\(name)")
}
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconset, "-o", "\(resDir)/AppIcon.icns"]
try proc.run()
proc.waitUntilExit()
try? FileManager.default.removeItem(atPath: iconset)
if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(1)
}
' "$ROOT_DIR" "$RES_DIR"

cp "$ROOT_DIR/assets/tray-icon@2x.png" "$RES_DIR/tray-icon@2x.png"
cp "$ROOT_DIR/assets/tray-icon-core@2x.png" "$RES_DIR/tray-icon-core@2x.png"
cp "$ROOT_DIR/assets/tray-icon-stopped@2x.png" "$RES_DIR/tray-icon-stopped@2x.png"
cp "$ROOT_DIR/assets/tray-icon-tun@2x.png" "$RES_DIR/tray-icon-tun@2x.png"

cat > "$CONTENTS/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>hiclash</string>
	<key>CFBundleExecutable</key>
	<string>hiclash</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>com.example.hiclash</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>hiclash</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${VERSION}</string>
	<key>LSMinimumSystemVersion</key>
	<string>13.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
EOF

echo "==> [4/4] Ad-hoc signing & verifying dist/hiclash.app..."
codesign --force --sign - "$RES_DIR/mihomo"
codesign --force --sign - "$RES_DIR/hiclash-helper"
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

if [[ "$BUILD_DMG" == "1" ]]; then
  echo "==> Packaging DMG & ZIP for v${VERSION} (${SWIFT_ARCH})..."
  ARTIFACT_BASE="hiclash-${VERSION}-macos-${SWIFT_ARCH}"
  ZIP_PATH="$ROOT_DIR/dist/${ARTIFACT_BASE}.zip"
  DMG_PATH="$ROOT_DIR/dist/${ARTIFACT_BASE}.dmg"
  STAGING="$ROOT_DIR/dist/.dmg-staging-${SWIFT_ARCH}"

  rm -rf "$ZIP_PATH" "$DMG_PATH" "$STAGING"
  ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

  mkdir -p "$STAGING"
  cp -R "$APP_DIR" "$STAGING/hiclash.app"
  ln -s /Applications "$STAGING/Applications"
  hdiutil create \
    -volname "hiclash ${VERSION}" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null
  rm -rf "$STAGING"

  (cd "$ROOT_DIR/dist" && shasum -a 256 "${ARTIFACT_BASE}.dmg" "${ARTIFACT_BASE}.zip" > "${ARTIFACT_BASE}.sha256")
  echo "✓ Created:"
  ls -lh "$DMG_PATH" "$ZIP_PATH" "$ROOT_DIR/dist/${ARTIFACT_BASE}.sha256"
fi

echo ""
echo "✓ Built $APP_DIR:"
du -sh "$APP_DIR" "$MACOS_DIR/hiclash" "$RES_DIR/mihomo" "$RES_DIR/AppIcon.icns"
