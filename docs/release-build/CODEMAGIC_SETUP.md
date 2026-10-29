# Building and debugging from Windows (Codemagic + TestFlight)

No Mac needed. Codemagic builds the app on a cloud Mac and uploads it to TestFlight on every push to `main`. You test on your iPhone through TestFlight and read logs and crashes from Windows.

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
