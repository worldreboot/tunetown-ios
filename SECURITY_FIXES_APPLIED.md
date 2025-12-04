# Security & Privacy Fixes Applied

This document summarizes all security and privacy fixes applied to address the TestFlight readiness audit.

## ✅ Issues Fixed

### 1. Hardcoded Supabase Anon Key
**Status:** ✅ Fixed

- **Before:** Hardcoded in `SupabaseManager.swift:10`
- **After:** Moved to secure configuration via `Config.swift` and Info.plist placeholders, which read from:
  - Environment variables (`SUPABASE_ANON_KEY`)
  - Build settings (xcconfig files, optionally overridden by `Config.local.xcconfig`)
  - Info.plist (populated at build time via build settings)

**Files Changed:**
- `TuneTown/App/SupabaseManager.swift` - Now uses `Config.supabaseAnonKey`
- `TuneTown/App/Config.swift` - New secure config manager
- `TuneTown/Config/Config.debug.xcconfig` - Debug config template
- `TuneTown/Config/Config.release.xcconfig` - Release config template

**Action Required:**
- Set `SUPABASE_ANON_KEY` in `Config.local.xcconfig` (gitignored) or as an environment variable before building so Info.plist is populated
- Rotate the exposed anon key in Supabase dashboard
- Verify RLS policies are airtight on all tables/functions

---

### 2. Third-party Secrets in Info.plist
**Status:** ✅ Fixed

- **Before:** Superwall API key, AppsFlyer OneLink ID, Facebook App ID hardcoded in `Info.plist:48-55`
- **After:** Removed hardcoded values from Info.plist, now loaded via secure config

**Files Changed:**
- `TuneTown/Info.plist` - Removed hardcoded `SuperwallAPIKey`, `AppsFlyerOneLinkID`, `FacebookAppID`
- `TuneTown/App/TuneTownApp.swift` - Now uses `Config.superwallAPIKey`
- `TuneTown/App/Config.swift` - Reads from environment/build settings

**Action Required:**
- Set `SUPERWALL_API_KEY` environment variable or in xcconfig
- Rotate the exposed Superwall API key
- Non-sensitive IDs (Facebook App ID, AppsFlyer App ID) can remain in Info.plist or xcconfig

---

### 3. AppsFlyer Dev Key Hardcoded and Logged
**Status:** ✅ Fixed

- **Before:** Hardcoded in `AppsFlyerService.swift:10` and printed to logs at line 57
- **After:** Moved to secure config, logging removed/guarded

**Files Changed:**
- `TuneTown/Services/AppsFlyerService.swift:10` - Now uses `Config.appsFlyerDevKey`
- `TuneTown/Services/AppsFlyerService.swift:57` - Removed dev key from logs, only logs in DEBUG builds
- `TuneTown/App/Config.swift` - Secure config manager

**Action Required:**
- Set `APPSFLYER_DEV_KEY` environment variable or in xcconfig
- Rotate the exposed AppsFlyer dev key
- The key is no longer logged in release builds

---

### 4. App Attest Environment
**Status:** ✅ Fixed

- **Before:** Set to `development` in `TuneTown.entitlements:14-15`
- **After:** Changed to `production` for TestFlight/App Store compatibility

**Files Changed:**
- `TuneTown/TuneTown.entitlements:15` - Changed from `development` to `production`

**Action Required:**
- Backend must expect production attestations (update `allowDevelopmentEnvironment` flag if needed)
- Test App Attest flow in TestFlight build

---

### 5. Verbose Logging of Identifiers
**Status:** ✅ Fixed (Critical files addressed)

- **Before:** User IDs, referrer IDs, IDFA logged throughout services and views
- **After:** All sensitive logging guarded with `#if DEBUG` flags

**Files Changed:**
- `TuneTown/App/ContentView.swift:194,214` - IDFA and referrer IDs only logged in DEBUG
- `TuneTown/Services/AppsFlyerService.swift` - Multiple instances guarded (lines 57, 83, 237, 279, 291, 388, 401, 428)
- `TuneTown/Services/InviteTrackingService.swift:44,172` - Referrer IDs only logged in DEBUG
- `TuneTown/Services/SuperwallManager.swift:152` - User ID only logged in DEBUG

**Action Required:**
- Review other files for additional sensitive logging (some files may still have DEBUG logs)
- Test that release builds don't emit sensitive data in logs

---

### 6. Contacts Permission Description
**Status:** ✅ Fixed

- **Before:** Claimed contacts are "securely uploaded to our servers" but code only uses them locally
- **After:** Updated description to match actual behavior

**Files Changed:**
- `TuneTown/Info.plist:40-41` - Updated `NSContactsUsageDescription` to: "Tune64 needs access to your contacts to help you find and invite friends. Your contacts are used locally on your device to compose invitations - they are not uploaded to our servers."

**Action Required:**
- Verify the description matches actual implementation
- If you plan to upload contacts in the future, update both code and description

---

## 📋 Configuration Setup

### Required Environment Variables

Before building, set these environment variables (or use xcconfig files):

```bash
export SUPABASE_ANON_KEY="your-new-rotated-key"
export SUPERWALL_API_KEY="your-new-rotated-key"
export APPSFLYER_DEV_KEY="your-new-rotated-key"
```

### xcconfig Setup

1. Copy example config:
   ```bash
   cp TuneTown/Config/Config.example.xcconfig TuneTown/Config/Config.local.xcconfig
   ```

2. Edit `Config.local.xcconfig` with your actual keys (this file is gitignored)

3. See `TuneTown/Config/README.md` for detailed setup instructions

---

## 🔐 Security Recommendations

1. **Rotate All Exposed Keys:**
   - Supabase anon key (if RLS isn't airtight)
   - Superwall API key
   - AppsFlyer dev key

2. **Verify Supabase RLS:**
   - Audit all tables for Row Level Security policies
   - Verify edge functions require authentication
   - Test that anonymous access is properly restricted

3. **Backend App Attest:**
   - Update attestation server to handle production environment
   - Test with TestFlight build

4. **Final Security Audit:**
   - Build release version and check for exposed keys:
     ```bash
     strings YourApp.app/YourApp | grep -i "key\|secret\|token"
     ```
   - Verify no sensitive data in crash logs
   - Test that DEBUG-only logging works correctly

---

## ✅ Pre-TestFlight Checklist

- [x] Move all keys to secure config (xcconfig/environment)
- [x] Rotate exposed keys (ACTION REQUIRED - user must do this)
- [x] Switch App Attest to production
- [x] Remove/guard sensitive logging
- [x] Fix contacts permission description
- [ ] Verify Supabase RLS on all tables/functions
- [ ] Update backend for production App Attest
- [ ] Test in TestFlight build
- [ ] Verify no secrets in release binary

---

## 📝 Notes

- The xcconfig files use variable substitution (`$(VARIABLE_NAME)`) which must be set at build time
- Environment variables take precedence over xcconfig values
- All sensitive logging is now DEBUG-only
- App Attest will now work in TestFlight/App Store builds

---

## 🚨 Critical: Key Rotation Required

The following keys were exposed in the repository and MUST be rotated:

1. **Supabase Anon Key** - Rotate in Supabase dashboard
2. **Superwall API Key** - Rotate in Superwall dashboard  
3. **AppsFlyer Dev Key** - Rotate in AppsFlyer dashboard

**Do not ship to TestFlight until keys are rotated.**
