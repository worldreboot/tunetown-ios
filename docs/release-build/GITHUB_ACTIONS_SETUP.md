# App Store builds with GitHub Actions

`.github/workflows/ios.yml` runs on GitHub's macOS runners:

- **Pull requests:** builds the app and runs the unit tests. It needs no secrets, so this is safe for pull requests from forks.
- **Pushes to `main`, or "Run workflow" on the Actions tab:** runs the tests, then signs the app, sets the next build number, builds the IPA and uploads it to App Store Connect. The build appears under TestFlight. You attach it to an App Store version yourself.

macOS minutes are free on public repositories. On a private repository they count 10× against the free allowance.

Codemagic (`codemagic.yaml`) uses the same signing commands. Its workflows are now manual-only, so a push to `main` doesn't upload two builds.

## One-time setup

Add these under the repository's **Settings → Secrets and variables → Actions**.

### Secrets

| Name | Value |
| --- | --- |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID from App Store Connect → Users and Access → Integrations → App Store Connect API |
| `APP_STORE_CONNECT_KEY_IDENTIFIER` | Key ID of a Team key with the **App Manager** role (the Codemagic key works) |
| `APP_STORE_CONNECT_PRIVATE_KEY` | Full contents of that key's `.p8` file, including the `-----BEGIN PRIVATE KEY-----` lines |
| `CERTIFICATE_PRIVATE_KEY` | Private key the Apple Distribution certificate is made from (see below) |
| `SENTRY_DSN` | Optional: Sentry project DSN, so the build reports crashes |
| `SENTRY_AUTH_TOKEN` | Optional: Sentry auth token, for uploading debug symbols |

### Variables

`SENTRY_ORG` and `SENTRY_PROJECT` are optional, and only needed with `SENTRY_AUTH_TOKEN`.

### Certificate key

Use the same key that is in Codemagic's `ios_signing` group, if you still have the file (`tune64_cert_key`). The build then reuses the existing distribution certificate.

If you don't have it, make a new one. The first build then creates a new Apple Distribution certificate:

```bash
ssh-keygen -t rsa -b 2048 -m PEM -f tune64_cert_key -q -N ""
```

Apple allows only a few distribution certificates per team. If that build fails because the limit is reached, revoke an unused one at developer.apple.com → Certificates. Keep the key file outside the repository and never commit it.

## Shipping a release

1. Bump `CFBundleShortVersionString` in `TuneTown/Info.plist` and `OneSignalNotificationServiceExtension/Info.plist`, then merge to `main`. The build number is set automatically: one more than the latest uploaded build.
2. Wait for the **iOS** workflow on the Actions tab to finish. Apple takes a few more minutes to process the upload.
3. In App Store Connect:
   - pick the build on the version page
   - attach any new in-app purchases
   - submit for review

The IPA and build logs are kept as a workflow artifact for 14 days.
