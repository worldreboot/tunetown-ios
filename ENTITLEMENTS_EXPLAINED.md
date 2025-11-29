# App Attest Entitlements Explained

## What I Added

I only added **one** entitlement for App Attest:

```xml
<key>com.apple.developer.devicecheck.app-attest</key>
<true/>
```

This is the **standard, required** entitlement for App Attest. This is what enables the capability.

---

## What You Added

You added this additional entitlement:

```xml
<key>com.apple.developer.devicecheck.appattest-environment</key>
<string>development</string>
```

---

## What is `appattest-environment`?

This entitlement specifies whether App Attest should run in **development** or **production** mode.

### Purpose:
- **Development mode:** Allows more relaxed verification for testing/debugging
- **Production mode:** Full security enforcement (default)

### Is It Required?
**No, it's optional.** The main `app-attest` entitlement is sufficient for App Attest to work.

### Common Values:
- `"development"` - For development/testing builds
- `"production"` - For App Store/TestFlight builds (default if not specified)

---

## Should You Keep It?

### ✅ Keep It If:
- You want to explicitly control development vs production mode
- Your build system needs different behavior in dev vs prod
- You're testing and want relaxed verification

### ❌ Remove It If:
- It's causing build/signing issues
- You don't need different dev/prod behavior
- You want to use the default (production) mode

---

## Potential Issues

### Issue 1: Portal Capability Mismatch
If you add `appattest-environment` in the entitlements file, but this capability isn't enabled in Apple Developer Portal, you might get signing errors.

**However:** This entitlement is typically managed automatically by Xcode and doesn't need to be explicitly enabled in the portal like the main `app-attest` capability.

### Issue 2: Build Configuration
If you set it to `"development"` but your provisioning profile expects production, there could be conflicts.

---

## Recommendation

### For Now (Development):
**Keep both entitlements** - having `development` mode is fine for local testing:

```xml
<key>com.apple.developer.devicecheck.app-attest</key>
<true/>
<key>com.apple.developer.devicecheck.appattest-environment</key>
<string>development</string>
```

### For Production (Later):
You can either:
1. **Remove the environment key** (uses default production mode)
2. **Change to `production`** when building for App Store
3. **Use build configuration** to set different values for Debug vs Release

---

## Quick Test

If you're getting build errors, try temporarily removing the environment entitlement:

```xml
<!-- Remove this temporarily -->
<!-- <key>com.apple.developer.devicecheck.appattest-environment</key>
<string>development</string> -->
```

Then build again. If it works, the environment entitlement might not be recognized by your current provisioning profile.

---

## Summary

| Entitlement | Added By | Required? | Purpose |
|------------|----------|-----------|---------|
| `com.apple.developer.devicecheck.app-attest` | Assistant | ✅ **YES** | Enables App Attest capability |
| `com.apple.developer.devicecheck.appattest-environment` | You | ❌ Optional | Sets dev/prod mode (optional) |

**Bottom line:** The main `app-attest` entitlement is all you need. The `appattest-environment` is optional and shouldn't cause issues, but if you're having signing problems, try removing it temporarily to see if that's the cause.

