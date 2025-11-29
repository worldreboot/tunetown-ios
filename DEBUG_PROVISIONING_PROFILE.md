# Debug: Provisioning Profile Missing Main App Attest Entitlement

## 🔴 The Problem

Your provisioning profile says it "Includes App Attest" but the **actual entitlement** `com.apple.developer.devicecheck.app-attest` is **missing** from the profile.

**What the profile HAS:**
- ✅ `com.apple.developer.devicecheck.appattest-environment` (environment setting)
- ✅ Other entitlements (Sign in with Apple, etc.)

**What the profile is MISSING:**
- ❌ `com.apple.developer.devicecheck.app-attest` (the main one!)

---

## 🎯 Root Cause

The provisioning profile was generated **before** the App Attest capability was properly enabled in Apple Developer Portal, OR the capability isn't actually enabled correctly in the portal.

---

## ✅ Solution Steps

### Step 1: Double-Check Apple Developer Portal

1. Go to: https://developer.apple.com/account/resources/identifiers/list
2. Find: `com.liglius.tunetown`
3. Click "Edit"
4. Look at the **"Capabilities"** tab
5. **Find "App Attest"** in the list
6. **Is the checkbox checked?**
   - If YES: Go to Step 2
   - If NO: Check it and click "Save", then wait 5 minutes

### Step 2: Verify What You See in Portal

Take a screenshot or note:
- Do you see **"App Attest"** as a capability?
- Is it checked?
- Do you see **"App Attest Opt-In"** as a separate option?
- What other App Attest related options do you see?

### Step 3: Delete and Force Regenerate Profile

**In Xcode:**

1. **Quit Xcode completely** (⌘ + Q)

2. **Delete ALL provisioning profiles:**
   ```bash
   rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*
   ```

3. **Clear Xcode derived data:**
   ```bash
   rm -rf ~/Library/Developer/Xcode/DerivedData/*
   ```

4. **Reopen Xcode**

5. **Go to Signing & Capabilities tab**

6. **Uncheck "Automatically manage signing"**
   - Wait 5 seconds

7. **Re-check "Automatically manage signing"**
   - Xcode will create a brand new profile
   - Wait for it to finish (may take 30-60 seconds)

8. **Click "Try Again" button**

9. **Wait 1-2 minutes** - Xcode needs to communicate with Apple's servers

10. **Build** (⌘ + B)

---

## 🔧 Alternative: Remove Environment Entitlement Temporarily

If Step 3 doesn't work, the environment entitlement might be causing Xcode to generate the wrong profile. Let's try with just the main entitlement:

### Temporarily Simplify Entitlements

Remove the environment entitlement, keep only the main one:

```xml
<!-- Only keep this one -->
<key>com.apple.developer.devicecheck.app-attest</key>
<true/>
```

Then:
1. Clean build folder (Shift + ⌘ + K)
2. Uncheck/recheck signing
3. Try building

If this works, then add the environment entitlement back.

---

## 🚨 If Still Not Working

### Check Portal App ID Status

The profile shows it was created on "Nov 27, 2025" - this might be a stale profile. Check:

1. **When did you enable App Attest in the portal?**
   - If less than 10 minutes ago, wait longer (can take 5-10 minutes to propagate)

2. **Try disabling and re-enabling in portal:**
   - Go to portal
   - Uncheck "App Attest"
   - Save
   - Wait 2 minutes
   - Check "App Attest" again
   - Save
   - Wait 5 minutes
   - Then regenerate profile in Xcode

3. **Check if you have multiple App IDs:**
   - Make sure you're editing the correct one: `com.liglius.tunetown`
   - There might be a different App ID with a similar name

---

## 📋 What Should Happen

**After Step 3, the profile pop-up should show:**

**Included Entitlements:**
- ✅ `com.apple.developer.devicecheck.app-attest` (THIS is what's missing!)
- ✅ `com.apple.developer.devicecheck.appattest-environment`
- ✅ Other entitlements...

**Missing Entitlements:** (should be 0)

---

## 🎯 Key Insight

The profile says "Includes App Attest" at a high level, but the **actual entitlement key** isn't in the profile. This means:

1. The capability might be partially enabled
2. OR Xcode generated the profile before the capability was fully enabled
3. OR there's a mismatch between portal and what Xcode can generate

The fix is to ensure the capability is 100% enabled in the portal, then force Xcode to create a completely fresh profile.

