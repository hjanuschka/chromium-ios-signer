#!/usr/bin/env bash
# Build the unsigned Chromium iOS nightly IPA from the local checkout and
# upload it as a GitHub release (tagged with a timestamp + revision).
#
# Usage:
#   ./build.sh            # build + package + upload
#   ./build.sh --sync     # additionally update the checkout first
#   ./build.sh --no-upload  # build + package only
set -euo pipefail

CHROMIUM_SRC="${CHROMIUM_SRC:-$HOME/chromium/src}"
OUT_DIR="out/ios"
DIST="$(cd "$(dirname "$0")" && pwd)/dist"
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"

DO_SYNC=0
DO_UPLOAD=1
for arg in "$@"; do
  case "$arg" in
    --sync) DO_SYNC=1 ;;
    --no-upload) DO_UPLOAD=0 ;;
    *) echo "unknown argument: $arg" >&2; exit 1 ;;
  esac
done

cd "$CHROMIUM_SRC"

if [[ "$DO_SYNC" == "1" ]]; then
  echo "==> Updating checkout"
  git rebase-update
  gclient sync
  # RBE configs are wiped by gclient runhooks; restore them.
  "$HOME/franken-rbe/mac-host/setup_mac_host_rbe.sh"
fi

if [[ ! -f "$OUT_DIR/args.gn" ]]; then
  echo "==> Seeding $OUT_DIR/args.gn"
  mkdir -p "$OUT_DIR"
  cat > "$OUT_DIR/args.gn" <<'EOF'
target_os  = "ios"
target_cpu = "arm64"
target_environment = "device"

use_system_xcode = true

use_remoteexec = true
use_siso       = true

is_debug           = false
is_component_build = false
symbol_level       = 0

# Produce an unsigned .app; users re-sign with their own identity.
ios_enable_code_signing = false

proprietary_codecs = true
EOF
fi

echo "==> gn gen $OUT_DIR"
gn gen "$OUT_DIR"

echo "==> Building chrome"
autoninja -C "$OUT_DIR" chrome

APP="$OUT_DIR/Chromium.app"
[[ -d "$APP" ]] || { echo "error: $APP not found" >&2; exit 1; }

DATE="$(date +%Y%m%d)"
STAMP="$(date +%Y%m%d-%H%M)"
REV="$(git rev-parse --short=12 HEAD)"
TAG="nightly-${STAMP}"
IPA_NAME="Chromium-iOS-nightly-${DATE}-${REV}.ipa"

echo "==> Packaging $IPA_NAME"
mkdir -p "$DIST"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/Payload"
cp -R "$APP" "$TMP/Payload/"
(cd "$TMP" && zip -qry "$DIST/$IPA_NAME" Payload)
(cd "$DIST" && shasum -a 256 "$IPA_NAME" > "$IPA_NAME.sha256")

XCODE_VERSION="$(xcodebuild -version | tr '\n' ' ')"
cat > "$DIST/latest.json" <<EOF
{
  "date": "$DATE",
  "tag": "$TAG",
  "revision": "$REV",
  "ipa": "$IPA_NAME",
  "sha256_file": "$IPA_NAME.sha256"
}
EOF

echo "==> Built $DIST/$IPA_NAME"

if [[ "$DO_UPLOAD" == "1" ]]; then
  echo "==> Creating GitHub release $TAG"
  cd "$REPO_DIR"
  gh release create "$TAG" \
    --title "Chromium iOS nightly $STAMP ($REV)" \
    --notes "$(cat <<NOTES
Unsigned Chromium iOS nightly build.

- Chromium revision: \`$REV\`
- Build date: $DATE
- Xcode: $XCODE_VERSION
- Target: arm64 device, is_debug=false, ios_enable_code_signing=false

This IPA is UNSIGNED and cannot be installed on a stock iOS device as-is.
Sign it with your own Apple developer identity -- see the README for
instructions (Xcode signer project or zsign).

Verify the checksum before signing/installing:

    shasum -a 256 -c $IPA_NAME.sha256
NOTES
)" \
    "$DIST/$IPA_NAME" \
    "$DIST/$IPA_NAME.sha256" \
    "$DIST/latest.json"
  echo "==> Release $TAG published"
fi
