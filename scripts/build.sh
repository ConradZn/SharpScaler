#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROJECT_NAME="SharpScaler"
BUNDLE_ID="org.sharpscaler.SharpScaler"
MODULE_VERSION="1.1.0"
XCODEPROJ="${ROOT_DIR}/${PROJECT_NAME}.xcodeproj"
BUILD_DIR="${ROOT_DIR}/build"
MACKERNELSDK_DIR="${ROOT_DIR}/MacKernelSDK"
LILU_KEXT_DIR="${ROOT_DIR}/Lilu.kext"

MACKERNELSDK_REPO="${MACKERNELSDK_REPO:-https://github.com/acidanthera/MacKernelSDK.git}"
LILU_VERSION="${LILU_VERSION:-latest}"
BUILD_BACKEND="${BUILD_BACKEND:-auto}" # auto | xcode | clt
TMP_DIR=""

cleanup() {
	if [ -n "${TMP_DIR}" ] && [ -d "${TMP_DIR}" ]; then
		rm -rf "${TMP_DIR}"
	fi
}
trap cleanup EXIT

log() {
	printf '[build] %s\n' "$*"
}

die() {
	printf '[build] ERROR: %s\n' "$*" >&2
	exit 1
}

usage() {
	cat <<EOF
Usage: $(basename "$0") [command]

Commands:
  deps       Download MacKernelSDK and Debug Lilu.kext into project root
  debug      Build Debug configuration (x86_64)
  release    Build Release configuration (x86_64)
  all        Build both Debug and Release configurations (default)
  clean      Remove build/ artifacts (use 'clean --all' to also remove SDK/Lilu)
  -h, --help Show this help message

Environment overrides:
  LILU_VERSION       Lilu release tag (default: latest, e.g. 1.7.2)
  MACKERNELSDK_REPO  Git URL for MacKernelSDK
  BUILD_BACKEND      auto (default: xcodebuild if installed, else CLT clang++), xcode, or clt
EOF
}

fetch_mackernelsdk() {
	if [ -d "${MACKERNELSDK_DIR}/Headers" ]; then
		log "MacKernelSDK already present at ${MACKERNELSDK_DIR}"
		return
	fi

	log "Cloning MacKernelSDK from ${MACKERNELSDK_REPO}..."
	rm -rf "${MACKERNELSDK_DIR}"
	git clone --depth 1 "${MACKERNELSDK_REPO}" "${MACKERNELSDK_DIR}"
}

resolve_lilu_debug_url() {
	if [ "${LILU_VERSION}" != "latest" ]; then
		printf 'https://github.com/acidanthera/Lilu/releases/download/%s/Lilu-%s-DEBUG.zip\n' \
			"${LILU_VERSION}" "${LILU_VERSION}"
		return
	fi

	local api_json url
	api_json="$(curl -fsSL "https://api.github.com/repos/acidanthera/Lilu/releases/latest")"
	url="$(printf '%s\n' "${api_json}" \
		| grep -Eo 'https://github\.com/acidanthera/Lilu/releases/download/[^"]+-DEBUG\.zip' \
		| head -n 1 || true)"

	if [ -z "${url}" ]; then
		die "Failed to resolve latest Lilu DEBUG release URL from GitHub API. Set LILU_VERSION explicitly (e.g. LILU_VERSION=1.7.2)."
	fi
	printf '%s\n' "${url}"
}

fetch_lilu_debug() {
	if [ -f "${LILU_KEXT_DIR}/Contents/Resources/Headers/kern_api.hpp" ]; then
		log "Debug Lilu.kext already present at ${LILU_KEXT_DIR}"
		return
	fi

	local url zip_path
	url="$(resolve_lilu_debug_url)"
	TMP_DIR="$(mktemp -d)"

	zip_path="${TMP_DIR}/Lilu-DEBUG.zip"
	log "Downloading Debug Lilu from ${url}..."
	curl -fsSL "${url}" -o "${zip_path}"

	log "Extracting Lilu.kext..."
	unzip -q "${zip_path}" -d "${TMP_DIR}/extracted"

	if [ ! -d "${TMP_DIR}/extracted/Lilu.kext" ]; then
		die "Downloaded Lilu archive does not contain Lilu.kext"
	fi

	rm -rf "${LILU_KEXT_DIR}"
	mv "${TMP_DIR}/extracted/Lilu.kext" "${LILU_KEXT_DIR}"

	rm -rf "${TMP_DIR}"
	TMP_DIR=""

	if [ ! -f "${LILU_KEXT_DIR}/Contents/Resources/Headers/kern_api.hpp" ]; then
		die "Extracted Lilu.kext is missing SDK headers (is it really a DEBUG build?)"
	fi

	log "Debug Lilu.kext ready at ${LILU_KEXT_DIR}"
}

ensure_deps() {
	fetch_mackernelsdk
	fetch_lilu_debug
}

has_xcodebuild() {
	command -v xcodebuild >/dev/null 2>&1 && xcodebuild -version >/dev/null 2>&1
}

check_plist() {
	if command -v plutil >/dev/null 2>&1; then
		plutil -lint "${ROOT_DIR}/Resources/Info.plist" >/dev/null
	fi
}

build_config_xcode() {
	local config="$1"
	local out_dir="${BUILD_DIR}/${config}"

	if [ ! -d "${XCODEPROJ}" ]; then
		die "Xcode project not found at ${XCODEPROJ}"
	fi

	log "Building ${PROJECT_NAME} (${config}, x86_64) via xcodebuild..."
	mkdir -p "${out_dir}"

	xcodebuild \
		-project "${XCODEPROJ}" \
		-target "${PROJECT_NAME}" \
		-configuration "${config}" \
		-arch x86_64 \
		ONLY_ACTIVE_ARCH=NO \
		CODE_SIGN_IDENTITY="" \
		CODE_SIGNING_REQUIRED=NO \
		CODE_SIGNING_ALLOWED=NO \
		SYMROOT="${BUILD_DIR}" \
		OBJROOT="${BUILD_DIR}/Intermediates" \
		CONFIGURATION_BUILD_DIR="${out_dir}" \
		build
}

build_config_clt() {
	local config="$1"
	local out_dir="${BUILD_DIR}/${config}"
	local obj_dir="${BUILD_DIR}/Intermediates/clt-${config}"
	local kext_dir="${out_dir}/${PROJECT_NAME}.kext"
	local macos_dir="${kext_dir}/Contents/MacOS"
	local bin_path="${macos_dir}/${PROJECT_NAME}"
	local info_c="${obj_dir}/${PROJECT_NAME}_info.c"

	command -v clang++ >/dev/null 2>&1 || die "clang++ not found (install Xcode or Command Line Tools)"

	log "Building ${PROJECT_NAME} (${config}, x86_64) via Command Line Tools clang++..."
	rm -rf "${kext_dir}" "${obj_dir}"
	mkdir -p "${macos_dir}" "${obj_dir}"

	cat > "${info_c}" <<EOF
#include <mach/mach_types.h>

extern kern_return_t _start(kmod_info_t *ki, void *data);
extern kern_return_t _stop(kmod_info_t *ki, void *data);
extern kern_return_t ${PROJECT_NAME}_kern_start(kmod_info_t *ki, void *data);
extern kern_return_t ${PROJECT_NAME}_kern_stop(kmod_info_t *ki, void *data);

__attribute__((visibility("default"))) KMOD_EXPLICIT_DECL(${BUNDLE_ID}, "${MODULE_VERSION}", _start, _stop)
__private_extern__ kmod_start_func_t *_realmain = ${PROJECT_NAME}_kern_start;
__private_extern__ kmod_stop_func_t *_antimain = ${PROJECT_NAME}_kern_stop;
__private_extern__ int _kext_apple_cc = __APPLE_CC__;
EOF

	local common_flags=(
		-arch x86_64
		-mkernel
		-fno-builtin
		-fno-common
		-DKERNEL
		-DKERNEL_PRIVATE
		-DDRIVER_PRIVATE
		-DAPPLE
		-DNeXT
		-DMODULE_VERSION="${MODULE_VERSION}"
		-DPRODUCT_NAME="${PROJECT_NAME}"
		-DLILU_CUSTOM_IOKIT_INIT=1
		-mmacosx-version-min=13.0
		-isystem "${MACKERNELSDK_DIR}/Headers"
		-isystem "${LILU_KEXT_DIR}/Contents/Resources"
		-I "${ROOT_DIR}/src"
		-Wall
		-Wextra
		-Wno-unused-parameter
		-Werror
	)

	local mode_flags=()
	if [ "${config}" = "Debug" ]; then
		mode_flags=(-DDEBUG=1 -O0 -g)
	else
		mode_flags=(-Os)
	fi

	local objs=()
	local info_obj="${obj_dir}/${PROJECT_NAME}_info.o"
	clang -std=gnu11 "${common_flags[@]}" "${mode_flags[@]}" -c "${info_c}" -o "${info_obj}"
	objs+=("${info_obj}")

	local cpp_sources=(
		"${LILU_KEXT_DIR}/Contents/Resources/Library/plugin_start.cpp"
		"${ROOT_DIR}/src/kern_start.cpp"
		"${ROOT_DIR}/src/kern_plugin.cpp"
	)

	local src base obj
	for src in "${cpp_sources[@]}"; do
		base="$(basename "${src}" .cpp)"
		obj="${obj_dir}/${base}.o"
		clang++ -std=gnu++14 -fapple-kext -fno-exceptions -fno-rtti "${common_flags[@]}" "${mode_flags[@]}" -c "${src}" -o "${obj}"
		objs+=("${obj}")
	done

	clang++ \
		-arch x86_64 \
		-mkernel \
		-nostdlib \
		-Xlinker -kext \
		-L"${MACKERNELSDK_DIR}/Library/x86_64" \
		-mmacosx-version-min=13.0 \
		"${objs[@]}" \
		-lkmod \
		-o "${bin_path}"

	if [ "${config}" = "Release" ]; then
		strip -x "${bin_path}"
	fi

	sed \
		-e "s/\$(EXECUTABLE_NAME)/${PROJECT_NAME}/g" \
		-e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/${BUNDLE_ID}/g" \
		-e "s/\$(PRODUCT_NAME:rfc1034identifier)/${PROJECT_NAME}/g" \
		-e "s/\$(PRODUCT_NAME)/${PROJECT_NAME}/g" \
		-e "s/\$(MODULE_VERSION)/${MODULE_VERSION}/g" \
		"${ROOT_DIR}/Resources/Info.plist" > "${kext_dir}/Contents/Info.plist"

	if command -v plutil >/dev/null 2>&1; then
		plutil -lint "${kext_dir}/Contents/Info.plist" >/dev/null
	fi
}

build_config() {
	local config="$1"
	local out_dir="${BUILD_DIR}/${config}"

	check_plist
	ensure_deps

	case "${BUILD_BACKEND}" in
		xcode)
			has_xcodebuild || die "xcodebuild not available. Install Xcode and run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
			build_config_xcode "${config}"
			;;
		clt)
			build_config_clt "${config}"
			;;
		auto)
			if has_xcodebuild; then
				build_config_xcode "${config}"
			else
				log "Full Xcode (xcodebuild) not detected; using Command Line Tools kext build."
				build_config_clt "${config}"
			fi
			;;
		*)
			die "Unsupported BUILD_BACKEND='${BUILD_BACKEND}' (use auto, xcode, or clt)"
			;;
	esac

	if [ ! -d "${out_dir}/${PROJECT_NAME}.kext" ]; then
		die "Expected build output missing: ${out_dir}/${PROJECT_NAME}.kext"
	fi

	log "Built ${out_dir}/${PROJECT_NAME}.kext"
}

clean_build() {
	log "Removing ${BUILD_DIR}..."
	rm -rf "${BUILD_DIR}"
	if [ "${1:-}" = "--all" ]; then
		log "Removing ${MACKERNELSDK_DIR} and ${LILU_KEXT_DIR}..."
		rm -rf "${MACKERNELSDK_DIR}" "${LILU_KEXT_DIR}"
	fi
}

main() {
	local cmd="${1:-all}"
	case "${cmd}" in
		deps)
			check_plist
			ensure_deps
			;;
		debug|Debug)
			build_config "Debug"
			;;
		release|Release)
			build_config "Release"
			;;
		all)
			build_config "Debug"
			build_config "Release"
			;;
		clean)
			clean_build "${2:-}"
			;;
		-h|--help|help)
			usage
			;;
		*)
			usage >&2
			die "Unknown command: ${cmd}"
			;;
	esac
}

main "$@"
