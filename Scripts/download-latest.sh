#!/usr/bin/env bash
# Download the latest unsigned Chromium iOS nightly IPA from GitHub releases
# into Prebuilt/ and verify its checksum.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PREBUILT="$REPO_DIR/Prebuilt"
# GitHub repo in owner/name form; defaults to this checkout's origin remote.
GH_REPO="${GH_REPO:-$(cd "$REPO_DIR" && gh repo view --json nameWithOwner -q .nameWithOwner)}"

mkdir -p "$PREBUILT"
cd "$PREBUILT"

echo "==> Fetching latest release info from $GH_REPO"
TAG="$(gh release list --repo "$GH_REPO" --limit 1 --json tagName -q '.[0].tagName')"
[[ -n "$TAG" ]] || { echo "error: no releases found in $GH_REPO" >&2; exit 1; }
echo "==> Latest release: $TAG"

rm -f ./*.ipa ./*.sha256 latest.json
gh release download "$TAG" --repo "$GH_REPO" --pattern '*.ipa' --pattern '*.sha256' --pattern 'latest.json'

IPA="$(ls ./*.ipa)"
echo "==> Verifying checksum"
shasum -a 256 -c "$IPA.sha256"

echo "==> Extracting Chromium.app"
rm -rf Payload Chromium.app
unzip -q "$IPA" 'Payload/*'
mv Payload/Chromium.app .
rmdir Payload

echo "==> Done: $PREBUILT/Chromium.app ($TAG)"
echo "Next: open ChromiumNightlySigner.xcodeproj, select your team + device, press Run."
echo "Or:   Scripts/resign-chromium.sh && Scripts/install.sh"
