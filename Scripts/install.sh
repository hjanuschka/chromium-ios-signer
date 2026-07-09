#!/usr/bin/env bash
# Install dist/Chromium-iOS-signed.ipa on a connected iOS device using
# Apple's devicectl (Xcode 15+).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
IPA="${1:-$REPO_DIR/dist/Chromium-iOS-signed.ipa}"

[[ -f "$IPA" ]] || {
  echo "error: $IPA not found. Run Scripts/resign-chromium.sh first." >&2
  exit 1
}

if [[ -z "${DEVICE:-}" ]]; then
  echo "==> Connected devices:"
  xcrun devicectl list devices
  # Pick the first connected device identifier automatically.
  DEVICE="$(xcrun devicectl list devices --hide-headers --columns Identifier 2>/dev/null | head -n 1 | tr -d '[:space:]')"
fi
[[ -n "$DEVICE" ]] || {
  echo "error: no device found. Plug in your iPhone/iPad (and trust this Mac)," >&2
  echo "or set DEVICE=<identifier> explicitly." >&2
  exit 1
}

echo "==> Installing $IPA on $DEVICE"
xcrun devicectl device install app --device "$DEVICE" "$IPA"
echo "==> Done. If launch fails, trust your developer profile on the device:"
echo "    Settings > General > VPN & Device Management"
