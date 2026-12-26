set -euo pipefail
TMPDIR=$(mktemp -d /tmp/audioguard_update.XXXXXX)
trap 'rm -rf "$TMPDIR"' EXIT

curl -fsSL "$TARBALL_URL" -o "$TMPDIR/release.tar.gz"
curl -fsSL "$CHECKSUM_URL" -o "$TMPDIR/release.tar.gz.sha256"

EXPECTED_SHA=$(awk '{print tolower($1)}' "$TMPDIR/release.tar.gz.sha256" | tr -d '[:space:]')
if [[ ! "$EXPECTED_SHA" =~ ^[0-9a-f]{64}$ ]]; then
    echo "Invalid SHA-256 checksum file." >&2
    exit 1
fi
ACTUAL_SHA=$(shasum -a 256 "$TMPDIR/release.tar.gz" | awk '{print tolower($1)}')
if [[ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]]; then
    echo "SHA-256 checksum mismatch for release archive." >&2
    exit 1
fi

mkdir -p "$TMPDIR/src"
tar -xzf "$TMPDIR/release.tar.gz" -C "$TMPDIR/src" --strip-components=1

ACTUAL_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$TMPDIR/src/src/Info.plist" 2>/dev/null || true)
if [[ "$ACTUAL_VERSION" != "$EXPECTED_VERSION" ]]; then
    echo "Version mismatch: expected $EXPECTED_VERSION, found ${ACTUAL_VERSION:-unknown}." >&2
    exit 1
fi

echo WOULD_INSTALL; test -f "$TMPDIR/src/install.sh" && echo install.sh-present
