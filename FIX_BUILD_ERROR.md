# Fix: Provisioning Profile Build Error

## 🔴 Error Message

```
Provisioning profile "iOS Team Provisioning Profile: com.liglius.tunetown" 
doesn't include the com.apple.developer.devicecheck.app-attest entitlement.
```

## 🎯 Root Cause

You added the App Attest entitlement to your `.entitlements` file, but the capability hasn't been enabled in your Apple Developer Portal yet. Xcode can't create a provisioning profile with an entitlement that isn't enabled for your App ID.

---

## ✅ Solution Options

### Option 1: Enable App Attest in Apple Developer Portal (Recommended)

This is the proper way to fix it and enables full App Attestation functionality.

#### Steps:

1. **Go to Apple Developer Portal:**
   - Visit: https://developer.apple.com/account/resources/identifiers/list
   - Sign in with your Apple Developer account

2. **Find Your App ID:**
   - Search for `com.liglius.tunetown`
   - Click on it to edit

3. **Enable App Attest:**
   - Scroll down to find "App Attest" capability
   - ✅ Check the box to enable it
   - Click "Save" or "Continue" (top right)

4. **In Xcode:**
   - Click the **"Try Again"** button in the error message
   - OR: Clean build folder (`Shift + ⌘ + K`)
   - Xcode will regenerate the provisioning profile with the new capability

---

### Option 2: Temporarily Remove Entitlement (Quick Fix)

If you need to build immediately and can't access Apple Developer Portal right now, you can temporarily remove the entitlement:

1. **Open:** `TuneTown/TuneTown.entitlements`
2. **Remove or comment out:**
   ```xml
   <!-- Temporarily remove until enabled in portal -->
   <!-- <key>com.apple.developer.devicecheck.app-attest</key>
   <true/> -->
   ```
3. **Build again** - should work without attestation

**Note:** This means App Attestation won't work, but the app will build and run.

---

## 🔧 Quick Fix Steps (Recommended)

### Step 1: Enable in Apple Developer Portal (5 minutes)

1. Go to: https://developer.apple.com/account/resources/identifiers/list
2. Click on your App ID (`com.liglius.tunetown`)
3. Click "Edit"
4. Find "App Attest" in the capabilities list
5. ✅ Check the box
6. Click "Save"

### Step 2: Refresh in Xcode

1. In Xcode, click the **"Try Again"** button in the error message
   - OR go to: **Product** → **Clean Build Folder** (`Shift + ⌘ + K`)
2. Xcode will automatically regenerate the provisioning profile
3. Build again (`⌘ + B`)

---

## 🎯 What Happens

**Before enabling in portal:**
- ❌ Provisioning profile doesn't have App Attest capability
- ❌ Xcode can't create a profile with entitlement that's not enabled
- ❌ Build fails

**After enabling in portal:**
- ✅ Capability enabled in Apple Developer Portal
- ✅ Xcode can create provisioning profile with App Attest
- ✅ Build succeeds
- ✅ App Attestation works on real devices

---

## 📋 Step-by-Step Screenshot Guide

### In Apple Developer Portal:

1. **Navigate to Identifiers:**
   ```
   Certificates, Identifiers & Profiles → Identifiers
   ```

2. **Find Your App ID:**
   - Search: `com.liglius.tunetown`
   - Click to edit

3. **Enable Capability:**
   - Scroll to "App Attest"
   - ✅ Enable it
   - Save

4. **Wait 1-2 minutes** for changes to propagate

### In Xcode:

1. **Click "Try Again"** in the error message
   - OR: Product → Clean Build Folder

2. **Wait for Xcode to regenerate profile**
   - You'll see "Provisioning profile updated" message

3. **Build again**
   - Should succeed!

---

## ✅ After Fixing

Once you enable it in the portal and Xcode regenerates the profile:

- ✅ Build succeeds
- ✅ App runs on simulator (attestation bypassed)
- ✅ App runs on real device
- ✅ Device registration works
- ✅ Full attestation verification active

---

## 🚨 Important Notes

1. **Automatic Signing Must Be Enabled:**
   - The checkbox "Automatically manage signing" must be checked (it is in your screenshot)
   - This lets Xcode automatically update provisioning profiles

2. **Team Must Be Selected:**
   - Your team "Naween Ahsan" is selected (good!)
   - This allows Xcode to manage profiles for you

3. **Capability Must Match:**
   - The entitlement in `.entitlements` file must match what's enabled in Apple Developer Portal
   - If they don't match, build fails (this is your current situation)

---

## 🎯 Summary

**The Error:** Provisioning profile doesn't include App Attest entitlement

**The Cause:** Capability enabled in code but not in Apple Developer Portal

**The Fix:** Enable App Attest in Apple Developer Portal, then let Xcode regenerate the profile

**Time:** ~5 minutes to enable in portal, then click "Try Again" in Xcode

