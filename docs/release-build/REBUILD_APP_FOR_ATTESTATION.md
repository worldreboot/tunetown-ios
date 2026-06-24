# Fix: Rebuild App to Use New Provisioning Profile

## 🔴 Problem

Even though Xcode shows the correct Bundle ID (`com.liglius.tunetown`) and provisioning profile, you're still getting "appId does not match" errors.

**Root Cause:** The app installed on your device was built with an **old provisioning profile** that had a different Bundle ID. Even though the profile is now correct, the installed app still has the old certificate embedded.

## ✅ Solution: Clean Build and Reinstall

### Step 1: Clean Build in Xcode

1. **Open Xcode**
2. **Product → Clean Build Folder** (`Shift + ⌘ + K`)
   - Wait for it to finish
3. **Quit Xcode** (`⌘ + Q`)

### Step 2: Delete Derived Data (Optional but Recommended)

```bash
rm -rf ~/Library/Developer/Xcode/DerivedData/*
```

### Step 3: Delete App from Device

1. **On your iOS device:**
   - Long-press the TuneTown app icon
   - Tap the "X" to delete it
   - Confirm deletion

**Why?** This removes the old App Attest key that was generated with the old Bundle ID.

### Step 4: Rebuild and Reinstall

1. **Reopen Xcode**
2. **Connect your device** (via USB or ensure it's on the same network)
3. **Select your device** as the build target
4. **Build and Run** (`⌘ + R`)

This will:
- Build the app with the **new provisioning profile**
- Generate a **new App Attest key** with the correct Bundle ID
- Install the fresh app on your device

### Step 5: Test Attestation

1. **Run the app** on your device
2. **Trigger device registration** (it should happen automatically on first launch)
3. **Check Fly.io logs:**
   ```bash
   cd attestation-server
   fly logs --app tunetown-attestation
   ```

The attestation should now succeed because:
- The app was built with the correct provisioning profile
- The App Attest key was generated with the correct Bundle ID
- The certificate in the attestation will match `com.liglius.tunetown`

## 🎯 Why This Happens

1. **App Attest keys are device-specific:**
   - Each device generates its own key pair
   - The key is tied to the Bundle ID in the provisioning profile used to sign the app
   - Once generated, the key persists until the app is deleted

2. **Provisioning profiles are cached:**
   - Xcode caches provisioning profiles locally
   - Even after updating the profile in the portal, the installed app still has the old certificate
   - A clean rebuild ensures the new profile is used

3. **The certificate is embedded at build time:**
   - The attestation certificate is generated from the provisioning profile
   - If the profile had the wrong Bundle ID when the app was built, the certificate will have the wrong Bundle ID
   - Rebuilding with the correct profile fixes this

## ✅ After Rebuilding

The Fly.io service should now accept the attestation because:
- The certificate will have the correct Bundle ID (`com.liglius.tunetown`)
- It will match the `BUNDLE_IDENTIFIER` secret in Fly.io
- The `node-app-attest` library will verify successfully

## 🔍 If It Still Fails

If you still get errors after rebuilding:

1. **Check Fly.io logs** for the actual Bundle ID detected:
   ```bash
   fly logs --app tunetown-attestation | grep "FOUND ACTUAL BUNDLE ID"
   ```

2. **Update Fly.io secret** if a different Bundle ID is detected:
   ```bash
   cd attestation-server
   fly secrets set BUNDLE_IDENTIFIER="<actual-bundle-id-from-logs>"
   fly deploy
   ```

3. **Verify provisioning profile in Xcode:**
   - Go to Signing & Capabilities
   - Click the info icon (ℹ️) next to "Provisioning Profile"
   - Verify it shows "App ID: com.liglius.tunetown"

