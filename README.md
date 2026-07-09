# Unofficial Chromium iOS Nightly

Unsigned nightly IPA builds of Chromium for iOS, plus tooling to sign and
install them with your own Apple developer identity.

The goal is to save you from compiling Chromium locally, which takes hours
and hundreds of GB. These builds are **unsigned** and cannot be installed on
a stock iPhone or iPad until you sign them yourself.

> These builds are **not Google Chrome** and are not affiliated with Google.
> They are unofficial Chromium builds made from the public Chromium source
> tree. No private Google API keys are included, so some Google-backed
> features may be unavailable or degraded.

## What each release contains

- `Chromium-iOS-nightly-<date>-<revision>.ipa` -- unsigned, arm64 device build
- `*.sha256` -- checksum
- `latest.json` -- date / revision / file names

Always verify the checksum before signing or installing:

```sh
shasum -a 256 -c Chromium-iOS-nightly-*.ipa.sha256
```

## Installing (pick one path)

### Path A: GUI tools (easiest)

Open the IPA in [Sideloadly](https://sideloadly.io/), AltStore, or SideStore
and sign with your own Apple ID.

Caveats: free Apple accounts get 7-day signatures and cannot sign the bundled
app extensions; most tools strip them automatically.

### Path B: Xcode signer project (recommended for developers)

One-time setup: add your Apple ID in Xcode (Settings > Accounts).

```sh
git clone https://github.com/hjanuschka/chromium-ios-signer
cd chromium-ios-signer
./Scripts/download-latest.sh
open ChromiumNightlySigner.xcodeproj
```

In Xcode: select your Personal Team in Signing & Capabilities, plug in your
iPhone, press Run. Building the tiny placeholder app makes Xcode create your
development certificate + provisioning profile, and a run-script phase
re-signs the prebuilt `Chromium.app` with them. Then:

```sh
./Scripts/install.sh
```

### Path C: pure Terminal (advanced)

Requires an existing Apple Development identity in your keychain and a cached
provisioning profile (running any app on your device from Xcode once creates
both).

```sh
./Scripts/download-latest.sh
./Scripts/resign-chromium.sh          # auto-detects identity + profile
./Scripts/install.sh
```

Overrides:

```sh
SIGN_IDENTITY="Apple Development: You (TEAMID)" \
PROFILE=/path/to/your.mobileprovision \
BUNDLE_ID=com.you.chromium \
./Scripts/resign-chromium.sh
```

### App extensions

Chromium ships several app extensions (Share, Widgets, Credential Provider,
Open, Intents). Signing them requires provisioning profiles with app-group
entitlements per extension bundle id, which personal (free) teams cannot
create. `resign-chromium.sh` therefore strips `PlugIns/` by default; set
`KEEP_EXTENSIONS=1` if your paid-team profiles cover them.

### Trusting your profile

After install: Settings > General > VPN & Device Management > trust your
developer profile. Free-account signatures expire after 7 days; just re-run
the signing + install steps.

## Building the nightly yourself (maintainer)

Needs: a Chromium checkout with `target_os = ["ios"]` in `.gclient`,
Xcode 26+, depot_tools, and `gh` authenticated.

```sh
./build.sh            # build out/ios, package IPA, publish GitHub release
./build.sh --sync     # update checkout first
./build.sh --no-upload
```

The GN config lives in `out/ios/args.gn` of the Chromium checkout (seeded by
`build.sh` if missing):

```gn
target_os  = "ios"
target_cpu = "arm64"
target_environment = "device"
is_debug = false
ios_enable_code_signing = false
proprietary_codecs = true
```

For a daily build, add a launchd job or cron entry running
`./build.sh --sync`.

## Security

Only install builds from sources you trust. Verify checksums. Signing an app
with your identity means it runs with your personal team's permissions on
your device -- read the scripts before running them; they are short.
