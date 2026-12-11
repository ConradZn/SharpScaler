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
ICON_SRC="${ROOT_DIR}/assets/icon-1024.png"
if [ ! -f "${ICON_SRC}" ]; then
	ICON_SRC="${ROOT_DIR}/Resources/AppIcon-1024.png"
fi

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RES_DIR}"

OBJ_DIR="$(mktemp -d)"
trap 'rm -rf "${OBJ_DIR}"' EXIT

clang \
	-O2 \
	-Wall \
	-Wextra \
	-fobjc-arc \
	-target x86_64-apple-macosx13.0 \
	-c "${ROOT_DIR}/app/SharpHiDPIBridge.m" \
	-o "${OBJ_DIR}/SharpHiDPIBridge.o"

swiftc \
	-O \
	-target x86_64-apple-macosx13.0 \
	-import-objc-header "${ROOT_DIR}/app/SharpHiDPIBridge.h" \
	-framework Cocoa \
	-framework CoreGraphics \
	-framework IOKit \
	"${ROOT_DIR}/app/SharpScalerApp.swift" \
	"${OBJ_DIR}/SharpHiDPIBridge.o" \
	-o "${BIN_PATH}"

ICON_PLIST_ENTRY=""
if [ -f "${ICON_SRC}" ] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
	ICONSET_DIR="$(mktemp -d)/AppIcon.iconset"
	mkdir -p "${ICONSET_DIR}"
	for sz in 16 32 128 256 512; do
		sips -z "${sz}" "${sz}" "${ICON_SRC}" --out "${ICONSET_DIR}/icon_${sz}x${sz}.png" >/dev/null
		dbl=$((sz * 2))
		sips -z "${dbl}" "${dbl}" "${ICON_SRC}" --out "${ICONSET_DIR}/icon_${sz}x${sz}@2x.png" >/dev/null
	done
	iconutil -c icns "${ICONSET_DIR}" -o "${RES_DIR}/AppIcon.icns"
	rm -rf "$(dirname "${ICONSET_DIR}")"
	ICON_PLIST_ENTRY=$'\t<key>CFBundleIconFile</key>\n\t<string>AppIcon</string>'
	printf '[build-app] Packaged AppIcon.icns from %s\n' "${ICON_SRC}"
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
	<string>1.2.0</string>
	<key>CFBundleVersion</key>
	<string>3</string>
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
