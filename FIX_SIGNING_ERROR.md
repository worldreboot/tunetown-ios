# Fix: Provisioning Profile Signing Error

## 🔴 Error

```
Provisioning profile doesn't include the com.apple.developer.devicecheck.app-attest entitlement 
and doesn't match the entitlements file's value for the com.apple.developer.devicecheck.app-attest-opt-in entitlement.
```

## ✅ What I Just Did

1. ✅ Removed `app-attest-opt-in` entitlement (was causing mismatch)
2. ✅ Kept only essential entitlements:
   - `app-attest` (required)
   - `appattest-environment` (optional, for dev mode)

---

## 🔧 Step-by-Step Fix

### Step 1: Verify Portal Configuration

1. Go to: https://developer.apple.com/account/resources/identifiers/list
2. Find your App ID: `com.liglius.tunetown`
3. Click "Edit"
4. **Verify "App Attest" is checked** (main capability)
   - If not checked, check it and click "Save"
   - Wait 1-2 minutes for Apple's servers to update
5. **DO NOT enable "App Attest Opt-In"** - we removed that from entitlements

### Step 2: Clear Xcode's Cached Profiles

**Option A: Delete Derived Data (Recommended)**
1. **Quit Xcode completely** (⌘ + Q)
2. Open Terminal and run:
   ```bash
   rm -rf ~/Library/Developer/Xcode/DerivedData/*
   rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*
   ```
3. **Reopen Xcode**

**Option B: Manual Clean in Xcode**
1. In Xcode, go to **Product → Clean Build Folder** (`Shift + ⌘ + K`)
2. Wait for it to finish

### Step 3: Force Regenerate Provisioning Profile

1. In Xcode, go to **Signing & Capabilities** tab (where the error is)
2. **Uncheck** "Automatically manage signing"
   - Wait 5 seconds
3. **Re-check** "Automatically manage signing"
   - Xcode will try to create a new profile
4. **Click "Try Again"** button (if it appears)
   - OR wait a moment for Xcode to finish

### Step 4: Verify Team is Selected

1. In **Signing & Capabilities** tab
2. Under "Team:", make sure your team is selected (should be "Naween Ahsan")
3. If not, select it from the dropdown

### Step 5: Build Again

1. Press **⌘ + B** to build
2. If it still fails, go to Step 6

---

## 🔄 Alternative: Manual Profile Regeneration

If automatic signing still fails:

### Step 6A: Delete and Regenerate Profile

1. **Quit Xcode**
2. Delete provisioning profiles:
   ```bash
   rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*
   ```
3. **Reopen Xcode**
4. Go to **Signing & Capabilities**
5. Uncheck/recheck "Automatically manage signing"
6. Wait for Xcode to download fresh profiles

### Step 6B: Check Portal for Profile Issues

1. Go to: https://developer.apple.com/account/resources/profiles/list
2. Look for profiles containing `com.liglius.tunetown`
3. If you see any, you can delete old ones (Xcode will create new ones)

---

## 🎯 Current Entitlements (Simplified)

```xml
<!-- REQUIRED: Main App Attest capability -->
<key>com.apple.developer.devicecheck.app-attest</key>
<true/>

<!-- OPTIONAL: Development environment setting -->
<key>com.apple.developer.devicecheck.appattest-environment</key>
<string>development</string>
```

**Removed:**
- ❌ `app-attest-opt-in` (was causing mismatch - removed)

---

## ✅ Success Indicators

After following the steps, you should see:
- ✅ No red error messages in Signing & Capabilities
- ✅ "Xcode Managed Profile" shown (not an error)
- ✅ Build succeeds (⌘ + B)

---

## 🚨 If Still Failing

### Check 1: Is "App Attest" Actually Enabled in Portal?

1. Go to portal
2. Edit your App ID
3. Take a screenshot of the "Capabilities" tab
4. Verify "App Attest" checkbox is actually checked

### Check 2: Wait Longer

- Portal changes can take 2-5 minutes to propagate
- After enabling in portal, wait 5 minutes
- Then try regenerating profile again

### Check 3: Try Minimal Entitlements

Temporarily remove the environment entitlement too:

```xml
<!-- Only keep the main one -->
<key>com.apple.developer.devicecheck.app-attest</key>
<true/>
```

If this works, then the environment entitlement might be the issue.

---

## 📋 Quick Checklist

- [ ] Removed `app-attest-opt-in` from entitlements ✅ (just did this)
- [ ] Verified "App Attest" is enabled in portal
- [ ] Waited 2-5 minutes after portal changes
- [ ] Quit Xcode completely
- [ ] Deleted cached profiles (Terminal commands)
- [ ] Reopened Xcode
- [ ] Unchecked/rechecked "Automatically manage signing"
- [ ] Verified team is selected
- [ ] Built again (⌘ + B)

---

## 🎯 Expected Result

After following these steps:
- ✅ No signing errors
- ✅ Provisioning profile regenerated with App Attest
- ✅ Build succeeds
- ✅ App runs on device

If it still fails, the error message should be different/more specific, which will help us debug further.

