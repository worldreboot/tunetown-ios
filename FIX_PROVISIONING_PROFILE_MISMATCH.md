# Fix: Provisioning Profile Bundle ID Mismatch

## 🔴 Problem
- Apple Developer Portal shows: `com.liglius.tunetown` ✅
- iOS app reports: `com.liglius.tunetown` ✅
- But certificate has different Bundle ID ❌

**Root Cause:** The provisioning profile used to sign the app doesn't match the App ID.

## ✅ Solution: Regenerate Provisioning Profile

### Step 1: Check Current Provisioning Profile in Xcode

1. **Open Xcode**
2. **Select your project** (TuneTown) in the navigator
3. **Select "TuneTown" target**
4. **Go to "Signing & Capabilities" tab**
5. **Look for "Provisioning Profile" section**
   - Click the **information icon (ℹ️)** next to it
   - This shows which profile is being used

### Step 2: Force Regenerate Profile

**Method A: Toggle Automatic Signing (Easiest)**

1. In **Signing & Capabilities** tab:
2. **Uncheck** "Automatically manage signing"
   - Wait 5 seconds
3. **Re-check** "Automatically manage signing"
   - Xcode will regenerate a new profile
4. **Verify** the profile shows the correct App ID

**Method B: Clean and Regenerate (More Thorough)**

1. **Quit Xcode completely** (⌘ + Q)

2. **Delete old provisioning profiles:**
   ```bash
   rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*
   ```

3. **Delete Derived Data:**
   ```bash
   rm -rf ~/Library/Developer/Xcode/DerivedData/*
   ```

4. **Reopen Xcode**

5. **Go to Signing & Capabilities tab**

6. **Xcode will automatically download fresh profiles**

7. **Build** (⌘ + B)

### Step 3: Verify Profile is Correct

1. In **Signing & Capabilities** tab:
2. Click the **information icon (ℹ️)** next to "Provisioning Profile"
3. **Verify it shows:**
   - Profile name contains: `com.liglius.tunetown`
   - App ID matches: `com.liglius.tunetown`
   - Capabilities include: `App Attest`

### Step 4: Rebuild and Test

1. **Clean Build Folder** (`Shift + ⌘ + K`)
2. **Build** (`⌘ + B`)
3. **Run on device** (not simulator - App Attest doesn't work on simulator)
4. **Check Fly.io logs** - the Bundle ID should now match

## 🎯 Why This Happens

- Provisioning profiles are **cached locally** by Xcode
- If you created/updated the App ID in the portal, Xcode might still be using an old profile
- The certificate in the attestation is generated from the provisioning profile
- If the profile has the wrong App ID, the certificate will have the wrong Bundle ID

## ✅ After Fixing

The Fly.io service should now accept the attestation because:
- The certificate will have the correct Bundle ID (`com.liglius.tunetown`)
- It will match the `BUNDLE_IDENTIFIER` secret in Fly.io
- The `node-app-attest` library will verify successfully

