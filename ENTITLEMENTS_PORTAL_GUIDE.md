# App Attest Entitlements vs Portal Capabilities

## 🔍 Understanding the Relationship

**In Apple Developer Portal:**
- You see **capabilities** (friendly names like "App Attest", "App Attest Opt-In")

**In Xcode Entitlements File:**
- You list **entitlements** (technical keys like `com.apple.developer.devicecheck.app-attest`)

**Key Point:** One capability in the portal can grant multiple entitlements automatically.

---

## ✅ What You Should Have

### In Apple Developer Portal:

1. **"App Attest"** (main capability)
   - ✅ This should be enabled (you did this earlier)
   - This automatically grants the `app-attest` entitlement

2. **"App Attest Opt-In"** (optional capability)
   - Enable this if you see it as an option
   - This grants the `app-attest-opt-in` entitlement

3. **Environment Setting** (configuration)
   - This might be a dropdown or text field
   - Set to "development" for local builds

### In Entitlements File:

```xml
<!-- REQUIRED: This is automatically granted by "App Attest" capability -->
<key>com.apple.developer.devicecheck.app-attest</key>
<true/>

<!-- OPTIONAL: If you see/enable "App Attest Opt-In" in portal -->
<key>com.apple.developer.devicecheck.app-attest-opt-in</key>
<true/>

<!-- OPTIONAL: Configuration for dev/prod environment -->
<key>com.apple.developer.devicecheck.appattest-environment</key>
<string>development</string>
```

---

## 🎯 What To Do

### Keep `app-attest` Entitlement ✅

**DO NOT comment it out!** Even though you don't see it as a separate option in the portal, it's automatically granted when you enable the "App Attest" capability.

**Why it's not visible:**
- The portal shows capabilities (user-friendly names)
- The entitlement is automatically included when the capability is enabled
- You still need to list it in the entitlements file

### Verify Portal Setup

1. Go to: https://developer.apple.com/account/resources/identifiers/list
2. Find your App ID: `com.liglius.tunetown`
3. Click "Edit"
4. Look for capabilities:
   - ✅ **"App Attest"** - Should be checked (main capability)
   - ⚠️ **"App Attest Opt-In"** - Check if you see it
   - ⚠️ **Environment setting** - Configure if you see it

5. Click "Save"

---

## ❓ If You Don't See "App Attest" in Portal

### Possible Reasons:

1. **Already enabled** - Check if it's already checked
2. **Different section** - Look in "Capabilities" tab vs "App Services" tab
3. **Account type** - Some capabilities require paid developer account
4. **Portal cache** - Refresh the page

### If Still Not Visible:

- The entitlement might still work if listed in the entitlements file
- Xcode will validate during build
- If build fails with signing error, then we need to investigate

---

## ✅ Recommended Configuration

### For Development:

**Keep all three entitlements** in your file:
```xml
<key>com.apple.developer.devicecheck.app-attest</key>
<true/>
<key>com.apple.developer.devicecheck.appattest-environment</key>
<string>development</string>
<key>com.apple.developer.devicecheck.app-attest-opt-in</key>
<true/>
```

**In Portal:**
- Enable "App Attest" (main capability)
- Enable "App Attest Opt-In" (if you see it)
- Set environment to "development" (if you see that option)

---

## 🔧 Troubleshooting

### Build Error: "Entitlement not in provisioning profile"

**Solution:**
1. Verify "App Attest" is enabled in portal
2. Force Xcode to regenerate profile (uncheck/recheck signing)
3. Clean build folder (`Shift + ⌘ + K`)

### Don't See Capability in Portal

**Solution:**
1. Make sure you're looking at the right App ID
2. Check "Capabilities" tab (not "App Services")
3. Refresh the page
4. Try logging out and back in

### Still Confused?

**Test approach:**
1. Keep all entitlements in the file
2. Enable all related capabilities in portal
3. Regenerate provisioning profile in Xcode
4. Build and see if it works

If it builds successfully, you're good! If it fails, we'll get a specific error message to fix.

---

## 📋 Summary

**DO NOT remove `app-attest` entitlement** - It's required and automatically granted by the "App Attest" capability in the portal.

**Keep all three entitlements** for now:
- `app-attest` (required - automatically granted)
- `appattest-environment` (optional - configuration)
- `app-attest-opt-in` (optional - if enabled in portal)

**In Portal:**
- Enable "App Attest" capability (main one)
- Enable "App Attest Opt-In" if you see it
- Configure environment if you see that option

