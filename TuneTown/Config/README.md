# Secure Configuration Setup

This directory contains secure configuration files for managing API keys and secrets. **Never commit production secrets to this repository.**

## Files

- `Config.debug.xcconfig` - Debug build configuration (committed)
- `Config.release.xcconfig` - Release build configuration (committed)
- `Config.example.xcconfig` - Example template (committed)
- `Config.local.xcconfig` - Local overrides (gitignored, create as needed)

## Required Secrets

These values must be set before building:

### Critical (Must Set):
- `SUPABASE_ANON_KEY` - Supabase anonymous key (public but should be rotated)
- `SUPERWALL_API_KEY` - Superwall API key (treat as compromised, rotate)
- `APPSFLYER_DEV_KEY` - AppsFlyer developer key (treat as compromised, rotate)

### Non-Sensitive (Can be in xcconfig):
- `SUPABASE_URL` - Supabase project URL
- `APPSFLYER_APP_ID` - AppsFlyer app ID
- `APPSFLYER_ONELINK_ID` - AppsFlyer OneLink template ID
- `FACEBOOK_APP_ID` - Facebook app ID

## Setup Options

### Option 1: Environment Variables (Recommended for CI/CD)

Set environment variables before building:

```bash
export SUPABASE_ANON_KEY="your-key-here"
export SUPERWALL_API_KEY="your-key-here"
export APPSFLYER_DEV_KEY="your-key-here"

xcodegen generate
xcodebuild ...
```

### Option 2: Local xcconfig File (Recommended for Local Development)

1. Copy the example file:
   ```bash
   cp TuneTown/Config/Config.example.xcconfig TuneTown/Config/Config.local.xcconfig
   ```

2. Edit `Config.local.xcconfig` with your actual keys:
   ```
   SUPABASE_ANON_KEY = your-actual-key
   SUPERWALL_API_KEY = your-actual-key
   APPSFLYER_DEV_KEY = your-actual-key
   ```

3. Update `project.yml` to include your local config:
   ```yaml
   configFiles:
     Debug: TuneTown/Config/Config.local.xcconfig
     Release: TuneTown/Config/Config.release.xcconfig
   ```

   Or manually include it in Xcode: Build Settings > Configuration Files > Include

### Option 3: Xcode Build Settings

1. Open the project in Xcode
2. Select the project in the navigator
3. Select the TuneTown target
4. Go to Build Settings
5. Search for "User-Defined"
6. Add the required keys as user-defined settings

### Option 4: CI/CD Secrets

For GitHub Actions, GitLab CI, etc., use secret management:
- Store secrets in your CI/CD platform's secret store
- Export as environment variables in your build script
- Never commit secrets to repository

## Security Notes

1. **Rotate all exposed keys** - The audit identified these keys are compromised:
   - Supabase anon key (if RLS isn't airtight)
   - Superwall API key
   - AppsFlyer dev key

2. **Verify Supabase RLS** - Ensure all tables/functions have proper Row Level Security policies

3. **No logging in release** - Sensitive values are never logged in release builds (DEBUG-only logging)

4. **App Attest** - Now set to production environment for TestFlight/App Store builds

## Verification

After setup, verify configuration:

1. Build the app in Debug mode
2. Check that `Config.swift` successfully loads all required values (Info.plist now contains placeholders that must be populated at build time)
3. Ensure no hardcoded keys appear in the built binary (check with `strings` command)

## Troubleshooting

**Error: "Missing required configuration key"**
- Set the missing key via one of the options above
- Ensure xcconfig files are properly included in build settings

**Keys not loading from xcconfig:**
- Regenerate Xcode project: `xcodegen generate`
- Check that configFiles are set correctly in project.yml
- Verify xcconfig syntax is correct (no extra quotes, proper formatting)

**Environment variables not working:**
- Ensure variables are set in the same shell session as the build
- For Xcode GUI builds, set variables in Scheme > Run > Arguments > Environment Variables
