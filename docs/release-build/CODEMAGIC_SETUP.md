# Building and debugging from Windows (Codemagic + TestFlight)

> Automatic builds now run on GitHub Actions (see [GITHUB_ACTIONS_SETUP.md](GITHUB_ACTIONS_SETUP.md)). The Codemagic workflows below are manual-only, as a fallback.

No Mac needed. Codemagic builds the app on a cloud Mac and uploads it to TestFlight. You test on your iPhone through TestFlight and read logs and crashes from Windows.

Everything here uses free tiers: Codemagic (about 500 macOS build minutes a month), Sentry (free developer plan), and the Apple Developer account you already have.

## One-time setup

### 1. App Store Connect API key

1. App Store Connect → **Users and Access** → **Integrations** → **App Store Connect API** → **Team Keys** → **+**.
2. Name it `Codemagic`, role **App Manager**, then **Generate**.
3. Download the `.p8` file (Apple only lets you download it once) and note the **Key ID** and **Issuer ID**.

### 2. Codemagic app

1. Sign up at [codemagic.io](https://codemagic.io) with GitHub and add the `tunetown-ios` repository. Pick **codemagic.yaml** as the configuration.
2. **Team settings → Integrations → Developer Portal → Manage keys** → add the key from step 1. Name it exactly `Tune64 App Store Connect` (it must match `integrations.app_store_connect` in `codemagic.yaml`).

### 3. Signing certificate key

Codemagic creates an Apple Distribution certificate from a private key you give it. Generate one (Git Bash):

```bash
ssh-keygen -t rsa -b 2048 -m PEM -f tune64_cert_key -q -N ""
```

In the Codemagic app → **Environment variables**, add `CERTIFICATE_PRIVATE_KEY` with the full contents of `tune64_cert_key`, group `ios_signing`, marked **Secret**. Keep the file somewhere safe outside the repo, and never commit it.

Apple allows only a few distribution certificates per team. If the first build fails because the limit is reached, revoke an unused one at developer.apple.com → Certificates.

### 4. Sentry (crash reports)

1. Sign up at [sentry.io](https://sentry.io) (free developer plan) and create a project with platform **Apple → iOS**.
2. Copy the project's **DSN**, and create an auth token under **Settings → Auth Tokens** (organization token).
3. In Codemagic → **Environment variables**, group `sentry`:
   - `SENTRY_DSN`: the DSN
   - `SENTRY_AUTH_TOKEN`: the auth token (Secret)
   - `SENTRY_ORG`: your organization slug
   - `SENTRY_PROJECT`: the project slug

To skip Sentry, delete the `- sentry` line in `codemagic.yaml`. The app then runs without crash reporting.

### 5. First build

Push to `main`, or start the **iOS TestFlight** workflow in Codemagic. A build takes about 15–25 minutes, then App Store Connect takes another 5–15 minutes to process it before it shows up in the TestFlight app.

The build number is set automatically to the latest TestFlight build + 1. The version (`CFBundleShortVersionString`) still comes from `TuneTown/Info.plist`.

## Installing builds straight onto your iPhone (no TestFlight)

`scripts/windows/install-build.ps1` starts the `ios-dev-device` workflow on Codemagic for your current branch, waits for it, downloads the development-signed IPA and installs it over USB. It skips TestFlight's processing wait, and the default Debug build includes all the `#if DEBUG` tooling.

### One-time setup

1. Install **Apple Devices** from the Microsoft Store and Python 3, plug in the iPhone, unlock it and tap **Trust**.
2. Get the iPhone's UDID:

   ```bash
   powershell -ExecutionPolicy Bypass -File scripts/windows/install-build.ps1 -DeviceId
   ```

   Add it in Codemagic → **Environment variables** as `IOS_DEVICE_UDID` in the `ios_signing` group. The workflow registers it as a development device.
3. Turn on **Developer Mode** on the iPhone: Settings → Privacy & Security → Developer Mode, then restart. If the switch isn't there, run `scripts\windows\.venv\Scripts\pymobiledevice3.exe amfi reveal-developer-mode` (it exists after the first run of either script).
4. In Codemagic, copy your API token from **User settings → Integrations → Codemagic API**, and the app ID from the app's URL (`codemagic.io/app/<app id>`). Save both for your Windows user:

   ```bash
   setx CODEMAGIC_API_TOKEN "your-token"
   ```

   ```bash
   setx CODEMAGIC_APP_ID "your-app-id"
   ```

   Open a new terminal afterwards so they take effect.

### Using it

Push your branch first (Codemagic builds from GitHub), then:

```bash
powershell -ExecutionPolicy Bypass -File scripts/windows/install-build.ps1
```

- `-Release`: optimized build. Use it to judge rhythm-game timing, since Debug builds run noticeably slower.
- `-Latest`: install the newest finished dev build of the branch without starting a new one.
- `-Ipa path\to\TuneTown.ipa`: install an IPA you downloaded from Codemagic yourself.
- `-Branch name`: build a branch other than the one checked out.

Development builds use Apple's sandbox for push notifications and purchases. If you register another iPhone later, delete the development provisioning profile Codemagic created (developer.apple.com → Profiles) so the next build makes one that includes the new device.

## Debugging from Windows

### Live logs from your iPhone

1. Install **Apple Devices** from the Microsoft Store (iPhone USB driver) and Python 3.
2. Plug in the iPhone, unlock it, and tap **Trust**.
3. Run:

```bash
powershell -ExecutionPolicy Bypass -File scripts/windows/device-logs.ps1
```

Filter or save output with `-Match RhythmPerf` or `-OutFile session.log`.

You'll see every `print()` from the app: `TuneTown/App/AppDiagnostics.swift` sends them to the unified log instead of stdout. During a song, the rhythm game logs a `[RhythmPerf]` line every 2 seconds with fps, frame times, input latency and audio drift.

### Crashes

- **Sentry**: each crash has the stack trace, a screenshot, and the last log lines before it.
- **App Store Connect → TestFlight → Crashes** also lists crashes and tester feedback.

### What App Store users get

Diagnostics only run in Debug and TestFlight installs (`AppDiagnostics.isEnabled`). App Store installs don't start Sentry or the rhythm perf stats, and their log text is redacted.
