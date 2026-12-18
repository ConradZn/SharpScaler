#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
APP_NAME="SharpScaler"
APP_DIR="${ROOT_DIR}/build/${APP_NAME}.app"
MACOS_DIR="${APP_DIR}/Contents/MacOS"
RES_DIR="${APP_DIR}/Contents/Resources"
BIN_PATH="${MACOS_DIR}/${APP_NAME}"
PLIST_PATH="${APP_DIR}/Contents/Info.plist"
ICON_SRC="${ROOT_DIR}/assets/icon-macos.png"
if [ ! -f "${ICON_SRC}" ]; then
	ICON_SRC="${ROOT_DIR}/assets/icon-1024.png"
fi
if [ ! -f "${ICON_SRC}" ]; then
	ICON_SRC="${ROOT_DIR}/Resources/AppIcon-1024.png"
fi

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RES_DIR}"

swiftc \
	-O \
	-target x86_64-apple-macosx13.0 \
	-framework SwiftUI \
	-framework Cocoa \
	-framework CoreGraphics \
	-framework IOKit \
	"${ROOT_DIR}/app/PlomaTheme.swift" \
	"${ROOT_DIR}/app/L10n.swift" \
	"${ROOT_DIR}/app/SharpScalerIcon.swift" \
	"${ROOT_DIR}/app/DisplayEngine.swift" \
	"${ROOT_DIR}/app/ScalerBridge.swift" \
	"${ROOT_DIR}/app/MenuBarPopoverView.swift" \
	"${ROOT_DIR}/app/StudioView.swift" \
	"${ROOT_DIR}/app/main.swift" \
	-o "${BIN_PATH}"

ICON_PLIST_ENTRY=""
if [ -f "${ICON_SRC}" ] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
	TMP_ICON_WORK="$(mktemp -d)"
	PADDED_ICON="${TMP_ICON_WORK}/icon-padded-1024.png"
	# Apply standard macOS HIG Dock padding (824x824 centered inside 1024x1024 + soft shadow)
	swift - "${ICON_SRC}" "${PADDED_ICON}" <<'SWIFT'
import AppKit
let srcPath = CommandLine.arguments[1]
let dstPath = CommandLine.arguments[2]
guard let img = NSImage(contentsOfFile: srcPath),
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
      ) else { exit(1) }
NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high
let cg = ctx.cgContext
cg.setShadow(offset: CGSize(width: 0, height: -14), blur: 24, color: NSColor.black.withAlphaComponent(0.28).cgColor)
img.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), from: .zero, operation: .sourceOver, fraction: 1.0)
NSGraphicsContext.restoreGraphicsState()
if let data = rep.representation(using: .png, properties: [:]) {
    try? data.write(to: URL(fileURLWithPath: dstPath))
}
SWIFT
	ICONSET_DIR="${TMP_ICON_WORK}/AppIcon.iconset"
	mkdir -p "${ICONSET_DIR}"
	for sz in 16 32 128 256 512; do
		sips -z "${sz}" "${sz}" "${PADDED_ICON}" --out "${ICONSET_DIR}/icon_${sz}x${sz}.png" >/dev/null
		dbl=$((sz * 2))
		sips -z "${dbl}" "${dbl}" "${PADDED_ICON}" --out "${ICONSET_DIR}/icon_${sz}x${sz}@2x.png" >/dev/null
	done
	iconutil -c icns "${ICONSET_DIR}" -o "${RES_DIR}/AppIcon.icns"
	rm -rf "${TMP_ICON_WORK}"
	ICON_PLIST_ENTRY=$'\t<key>CFBundleIconFile</key>\n\t<string>AppIcon</string>'
	printf '[build-app] Packaged HIG-padded AppIcon.icns from %s\n' "${ICON_SRC}"
fi

cat > "${PLIST_PATH}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>SharpScaler</string>
${ICON_PLIST_ENTRY}
	<key>CFBundleIdentifier</key>
	<string>org.sharpscaler.SharpScalerApp</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>SharpScaler</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>2.2.0</string>
	<key>CFBundleVersion</key>
	<string>8</string>
	<key>LSMinimumSystemVersion</key>
	<string>13.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
EOF

plutil -lint "${PLIST_PATH}" >/dev/null
codesign --force --deep --sign - "${APP_DIR}" >/dev/null 2>&1 || true

printf '[build-app] Built %s\n' "${APP_DIR}"
