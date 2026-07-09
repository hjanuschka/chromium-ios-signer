#!/usr/bin/env bash
# Re-sign Prebuilt/Chromium.app with a local Apple Development identity and
# provisioning profile, producing dist/Chromium-iOS-signed.ipa.
#
# Works in two modes:
#   1. Invoked as an Xcode run-script phase of ChromiumNightlySigner: reuses
#      the identity and embedded profile Xcode just created for the dummy app.
#   2. Invoked manually: picks the first Apple Development identity from the
#      keychain and a cached provisioning profile, or use env overrides:
#        SIGN_IDENTITY="Apple Development: You (TEAMID)"
#        PROFILE=/path/to/profile.mobileprovision
#        BUNDLE_ID=com.yourname.chromium
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_SRC="$REPO_DIR/Prebuilt/Chromium.app"
WORK="$REPO_DIR/dist/resign-work"
OUT_IPA="$REPO_DIR/dist/Chromium-iOS-signed.ipa"

[[ -d "$APP_SRC" ]] || {
  echo "error: $APP_SRC not found. Run Scripts/download-latest.sh first." >&2
  exit 1
}

# --- Locate signing identity -------------------------------------------------
if [[ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]]; then
  # Running inside Xcode: use the identity Xcode resolved (SHA-1 hash form).
  IDENTITY="$EXPANDED_CODE_SIGN_IDENTITY"
elif [[ -n "${SIGN_IDENTITY:-}" ]]; then
  IDENTITY="$SIGN_IDENTITY"
else
  IDENTITY="$(security find-identity -v -p codesigning \
    | sed -n 's/.*"\(Apple Development:.*\)"/\1/p' | head -n 1)"
fi
[[ -n "$IDENTITY" ]] || {
  echo "error: no Apple Development signing identity found." >&2
  echo "Open Xcode once, add your Apple ID, and run any app on your device." >&2
  exit 1
}
echo "==> Signing identity: $IDENTITY"

# --- Locate provisioning profile ----------------------------------------------
if [[ -n "${PROFILE:-}" ]]; then
  : # explicit override
elif [[ -n "${TARGET_BUILD_DIR:-}" && -f "$TARGET_BUILD_DIR/${FULL_PRODUCT_NAME:-}/embedded.mobileprovision" ]]; then
  # Running inside Xcode: reuse the profile embedded in the dummy app.
  PROFILE="$TARGET_BUILD_DIR/$FULL_PRODUCT_NAME/embedded.mobileprovision"
else
  PROFILE="$(find \
    "$HOME/Library/MobileDevice/Provisioning Profiles" \
    "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" \
    -name '*.mobileprovision' 2>/dev/null | head -n 1)"
fi
[[ -n "$PROFILE" && -f "$PROFILE" ]] || {
  echo "error: no provisioning profile found." >&2
  echo "Run the ChromiumNightlySigner Xcode project once on your device." >&2
  exit 1
}
echo "==> Provisioning profile: $PROFILE"

# Bundle id from the profile (application-identifier minus the team prefix).
PROFILE_PLIST="$(mktemp)"
security cms -D -i "$PROFILE" > "$PROFILE_PLIST"
TEAM_ID="$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' "$PROFILE_PLIST")"
APP_ID="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$PROFILE_PLIST")"
PROFILE_BUNDLE_ID="${APP_ID#"$TEAM_ID".}"
BUNDLE_ID="${BUNDLE_ID:-$PROFILE_BUNDLE_ID}"
if [[ "$BUNDLE_ID" == "*" ]]; then
  BUNDLE_ID="com.$(id -un).chromium.nightly"
fi
echo "==> Team: $TEAM_ID  Bundle id: $BUNDLE_ID"

# --- Prepare app copy ----------------------------------------------------------
rm -rf "$WORK"
mkdir -p "$WORK/Payload"
cp -R "$APP_SRC" "$WORK/Payload/Chromium.app"
APP="$WORK/Payload/Chromium.app"

# Personal (free) teams cannot sign app extensions with the required app-group
# entitlements; strip the PlugIns to keep the main browser installable.
if [[ "${KEEP_EXTENSIONS:-0}" != "1" ]]; then
  echo "==> Removing app extensions (set KEEP_EXTENSIONS=1 to keep them)"
  rm -rf "$APP/PlugIns"
fi

# Rebrand bundle id to match the provisioning profile.
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$APP/Info.plist"

# Entitlements: development signing baseline.
ENTITLEMENTS="$WORK/entitlements.plist"
cat > "$ENTITLEMENTS" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>application-identifier</key>
  <string>$TEAM_ID.$BUNDLE_ID</string>
  <key>com.apple.developer.team-identifier</key>
  <string>$TEAM_ID</string>
  <key>get-task-allow</key>
  <true/>
</dict>
</plist>
EOF

# --- Sign ----------------------------------------------------------------------
echo "==> Signing"
cp "$PROFILE" "$APP/embedded.mobileprovision"
codesign --remove-signature "$APP" 2>/dev/null || true
# Sign nested frameworks first, then the app.
while IFS= read -r -d '' fw; do
  codesign --force --sign "$IDENTITY" --timestamp=none "$fw"
done < <(find "$APP/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) -print0 2>/dev/null)
codesign --force --sign "$IDENTITY" --timestamp=none \
  --entitlements "$ENTITLEMENTS" "$APP"

echo "==> Verifying"
codesign --verify --deep "$APP"

# --- Package -------------------------------------------------------------------
mkdir -p "$(dirname "$OUT_IPA")"
rm -f "$OUT_IPA"
(cd "$WORK" && zip -qry "$OUT_IPA" Payload)
rm -f "$PROFILE_PLIST"

echo "==> Signed IPA: $OUT_IPA"
echo "Install with: Scripts/install.sh"
