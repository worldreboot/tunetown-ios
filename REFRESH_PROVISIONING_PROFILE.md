# How to Refresh Provisioning Profile After Enabling Capability

## Problem
You enabled App Attest in Apple Developer Portal, but Xcode is still using the old provisioning profile that doesn't include the capability.

## Solution: Force Xcode to Regenerate Profile

### Method 1: Using Xcode UI (Easiest)

1. **In Xcode, go to Signing & Capabilities tab:**
   - Select your project in left sidebar
   - Select "TuneTown" target
   - Click "Signing & Capabilities" tab

2. **Uncheck "Automatically manage signing":**
   - This will remove the old profile

3. **Check "Automatically manage signing" again:**
   - Xcode will regenerate a new profile with the updated capabilities

4. **Click "Try Again" if error appears:**
   - Or wait a moment for Xcode to fetch the new profile

5. **Build again** (`⌘ + B`)

---

### Method 2: Delete Provisioning Profile Manually (More Thorough)

1. **Quit Xcode completely**

2. **Delete old provisioning profiles:**
   ```bash
   # Open Terminal and run:
   rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*
   ```

3. **Delete Derived Data:**
   ```bash
   rm -rf ~/Library/Developer/Xcode/DerivedData/*
   ```

4. **Reopen Xcode**

5. **Go to Signing & Capabilities tab**

6. **Xcode will automatically download fresh profiles with the new capability**

7. **Build** (`⌘ + B`)

---

### Method 3: Download Profile from Portal (Advanced)

1. **Go to Apple Developer Portal:**
   - https://developer.apple.com/account/resources/profiles/list

2. **Find your provisioning profile:**
   - Look for profiles containing `com.liglius.tunetown`
   - Delete old ones (or wait for them to expire)

3. **In Xcode:**
   - Clean Build Folder (`Shift + ⌘ + K`)
   - Xcode will automatically create a new profile with updated capabilities

4. **Build** (`⌘ + B`)

---

## Why This Happens

- When you enable a capability in Apple Developer Portal, it updates the App ID
- But Xcode already downloaded the old provisioning profile before the change
- Xcode caches profiles locally and doesn't automatically refresh them
- You need to force Xcode to regenerate/download a new profile

---

## Quick Checklist

- [ ] Enabled App Attest in Apple Developer Portal ✅
- [ ] Clicked "Save" in portal
- [ ] Waited 1-2 minutes for changes to propagate
- [ ] Unchecked/Rechecked "Automatically manage signing" in Xcode
- [ ] Clean Build Folder (`Shift + ⌘ + K`)
- [ ] Build again (`⌘ + B`)

---

## If Still Failing

1. **Check portal saved successfully:**
   - Go back to portal
   - Edit the App ID again
   - Verify App Attest checkbox is still checked

2. **Verify team is correct in Xcode:**
   - Signing & Capabilities tab
   - Team should be "Naween Ahsan"
   - If wrong, select correct team

3. **Try Method 2 (delete profiles manually)**
   - Sometimes Xcode caches aggressively

4. **Check Xcode Console for detailed errors:**
   - Window → Devices and Simulators
   - Look for signing errors

