#!/usr/bin/env bash
set -euo pipefail

# AudioGuard Installer for macOS
# Repository: https://github.com/benny2168/audioguard

echo "========================================"
echo "      Installing AudioGuard for macOS   "
echo "========================================"

APP_NAME="AudioGuard"
INSTALL_DIR="/Applications"
APP_BUNDLE="${INSTALL_DIR}/${APP_NAME}.app"
TEMP_DIR=$(mktemp -d /tmp/audioguard_build.XXXXXX)

cleanup() {
    rm -rf "${TEMP_DIR}"
}
trap cleanup EXIT

# 1. Check for Swift compiler
if ! command -v swiftc >/dev/null 2>&1; then
    echo "❌ Error: 'swiftc' is required. Please install Xcode Command Line Tools by running:"
    echo "   xcode-select --install"
    exit 1
fi

# 2. Determine source location (local directory or verified tagged GitHub release)
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
fi

if [ -n "${SCRIPT_DIR}" ] && [ -f "${SCRIPT_DIR}/src/main.swift" ] && [ -f "${SCRIPT_DIR}/src/Info.plist" ]; then
    echo "📁 Using local source files from ${SCRIPT_DIR}/src..."
    SRC_DIR="${SCRIPT_DIR}"
else
    echo "🌐 Fetching latest verified release from GitHub..."
    if [ -n "${AUDIOGUARD_VERSION:-}" ]; then
        RELEASE_API_URL="https://api.github.com/repos/benny2168/audioguard/releases/tags/v${AUDIOGUARD_VERSION#v}"
    else
        RELEASE_API_URL="https://api.github.com/repos/benny2168/audioguard/releases/latest"
    fi

    RELEASE_JSON=$(curl -fsSL -H "Accept: application/vnd.github.v3+json" -H "User-Agent: AudioGuard-Installer" "${RELEASE_API_URL}")
    read -r EXPECTED_VERSION TARBALL_URL CHECKSUM_URL < <(
        RELEASE_JSON="${RELEASE_JSON}" python3 -c '
import json, os, sys
data = json.loads(os.environ["RELEASE_JSON"])
if data.get("draft") or data.get("prerelease"):
    sys.exit("Refusing draft or prerelease.")
tag = (data.get("tag_name") or "").strip()
ver = tag[1:] if tag.lower().startswith("v") else tag
tar_url = sha_url = ""
tar_name = ""
for a in data.get("assets", []):
    name = a.get("name", "")
    url = a.get("browser_download_url", "")
    if not url.startswith("https://"):
        continue
    if name.endswith(".tar.gz") and not tar_url:
        tar_url, tar_name = url, name
    elif name.endswith(".tar.gz.sha256") and not sha_url:
        sha_url = url
if tar_name:
    for a in data.get("assets", []):
        if a.get("name") == tar_name + ".sha256" and a.get("browser_download_url", "").startswith("https://"):
            sha_url = a["browser_download_url"]
            break
if not ver or not tar_url or not sha_url:
    sys.exit("Missing release tag, tarball, or SHA-256 asset.")
print(ver, tar_url, sha_url)
'
    )

    echo "🔒 Downloading AudioGuard v${EXPECTED_VERSION} and verifying SHA-256..."
    curl -fsSL "${TARBALL_URL}" -o "${TEMP_DIR}/release.tar.gz"
    curl -fsSL "${CHECKSUM_URL}" -o "${TEMP_DIR}/release.tar.gz.sha256"

    EXPECTED_SHA=$(awk '{print tolower($1)}' "${TEMP_DIR}/release.tar.gz.sha256" | tr -d '[:space:]')
    if [[ ! "${EXPECTED_SHA}" =~ ^[0-9a-f]{64}$ ]]; then
        echo "❌ Error: Invalid SHA-256 checksum file." >&2
        exit 1
    fi
    ACTUAL_SHA=$(shasum -a 256 "${TEMP_DIR}/release.tar.gz" | awk '{print tolower($1)}')
    if [ "${ACTUAL_SHA}" != "${EXPECTED_SHA}" ]; then
        echo "❌ Error: SHA-256 checksum mismatch for release archive." >&2
        exit 1
    fi

    SRC_DIR="${TEMP_DIR}/source"
    mkdir -p "${SRC_DIR}"
    tar -xzf "${TEMP_DIR}/release.tar.gz" -C "${SRC_DIR}" --strip-components=1

    ACTUAL_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${SRC_DIR}/src/Info.plist" 2>/dev/null || true)
    if [ "${ACTUAL_VERSION}" != "${EXPECTED_VERSION}" ]; then
        echo "❌ Error: Version mismatch (expected ${EXPECTED_VERSION}, found ${ACTUAL_VERSION:-unknown})." >&2
        exit 1
    fi
fi

PLIST_FILE="${SRC_DIR}/src/Info.plist"
ICON_FILE="${SRC_DIR}/src/AppIcon.icns"

# 3. Create App Bundle
echo "📦 Building ${APP_NAME}.app..."
mkdir -p "${TEMP_DIR}/${APP_NAME}.app/Contents/MacOS"
mkdir -p "${TEMP_DIR}/${APP_NAME}.app/Contents/Resources"

cp "${PLIST_FILE}" "${TEMP_DIR}/${APP_NAME}.app/Contents/Info.plist"
if [ -f "${ICON_FILE}" ]; then
    cp "${ICON_FILE}" "${TEMP_DIR}/${APP_NAME}.app/Contents/Resources/AppIcon.icns"
fi

# 4. Compile Swift Binary
swiftc -O "${SRC_DIR}"/src/*.swift \
    -o "${TEMP_DIR}/${APP_NAME}.app/Contents/MacOS/${APP_NAME}" \
    -framework Cocoa \
    -framework CoreAudio \
    -framework UserNotifications \
    -framework ServiceManagement

# 5. Ad-hoc Codesign
codesign -s - --force "${TEMP_DIR}/${APP_NAME}.app" >/dev/null 2>&1 || true

# 6. Stop running instance if present
killall "${APP_NAME}" >/dev/null 2>&1 || true
sleep 1

# 7. Install to /Applications
echo "🚀 Installing to ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
cp -R "${TEMP_DIR}/${APP_NAME}.app" "${INSTALL_DIR}/"

# 8. Launch App
open "${APP_BUNDLE}" 2>/dev/null || open -a "${APP_BUNDLE}" 2>/dev/null || "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}" &

echo "========================================"
echo "✅ AudioGuard successfully installed!"
echo "Look for the speaker icon in your Menu Bar."
echo "========================================"
