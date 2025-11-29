# Xcode Clean and Rebuild Guide

## How to Clean and Rebuild Your Project

After enabling App Attest capability in Apple Developer Portal, you need to clean and rebuild to pick up the updated provisioning profile.

---

## Method 1: Using Menu Bar (Recommended)

### Step 1: Clean Build Folder
1. **Open Xcode** with your project
2. Click **Product** in the menu bar (at the top)
3. Hold **Option (⌥)** key
4. Click **Clean Build Folder...** (it appears when you hold Option)
   - Shortcut: **Shift + ⌘ + K**

**OR** simply:
- Press **Shift + ⌘ + K** (this does "Clean Build Folder")

### Step 2: Rebuild
1. Click **Product** in the menu bar
2. Click **Build**
   - Shortcut: **⌘ + B**

**OR** simply:
- Press **⌘ + B** to build
- Press **⌘ + R** to build and run

---

## Method 2: Keyboard Shortcuts (Fastest)

### Clean Build Folder
```
Shift + ⌘ + K
```
(Shift + Command + K)

### Build
```
⌘ + B
```
(Command + B)

### Build and Run
```
⌘ + R
```
(Command + R)

---

## Method 3: Delete Derived Data (Most Thorough)

If cleaning doesn't work, you can delete derived data:

1. **Xcode** → **Settings** (or **Preferences** on older versions)
   - Shortcut: **⌘ + ,** (Command + Comma)
2. Click **Locations** tab
3. Click the **arrow icon (→)** next to "Derived Data" path
4. This opens Finder to the Derived Data folder
5. **Quit Xcode**
6. Delete the folder for your project (usually named `TuneTown-xxxxx`)
7. **Reopen Xcode**
8. **Clean Build Folder** (Shift + ⌘ + K)
9. **Build** (⌘ + B)

---

## What Happens When You Clean

1. **Removes compiled objects** - Forces Xcode to recompile everything
2. **Clears cached files** - Removes old build artifacts
3. **Refreshes provisioning profiles** - Xcode will re-download/update profiles with new capabilities

---

## After Enabling App Attest Capability

### Recommended Steps:

1. **Enable capability in Apple Developer Portal** (if not done yet)
2. **Clean Build Folder** in Xcode (Shift + ⌘ + K)
3. **Close Xcode** (optional, but helps refresh everything)
4. **Reopen Xcode**
5. **Build** (⌘ + B) to verify it compiles
6. **Build and Run** (⌘ + R) on a real device

### What to Look For:

**In Xcode Console (after build):**
- Look for any signing/capability warnings
- Should see "Signing for TuneTown requires a development team"

**In App Logs (after running):**
- Should see attestation logs if capability is enabled
- Check device registration status

---

## Common Issues & Solutions

### Issue: "Signing for TuneTown requires a development team"
**Solution:**
1. Select your project in Xcode (left sidebar)
2. Select **TuneTown** target
3. Go to **Signing & Capabilities** tab
4. Select your **Team** (should show your team name)
5. Ensure **Automatically manage signing** is checked

### Issue: "Provisioning profile doesn't include App Attest capability"
**Solution:**
1. Ensure capability is enabled in Apple Developer Portal
2. Clean build folder (Shift + ⌘ + K)
3. Quit and reopen Xcode
4. Let Xcode regenerate provisioning profile

### Issue: Build succeeds but capability not working
**Solution:**
1. Verify entitlements file has App Attest capability
2. Check **Signing & Capabilities** tab shows "App Attest" capability
3. Delete Derived Data (Method 3 above)
4. Clean and rebuild

---

## Quick Reference

| Action | Keyboard Shortcut | Menu Location |
|--------|------------------|---------------|
| Clean Build Folder | Shift + ⌘ + K | Product → (Hold Option) → Clean Build Folder |
| Build | ⌘ + B | Product → Build |
| Build and Run | ⌘ + R | Product → Run |
| Clean | ⌘ + Shift + K | Product → Clean (different from Clean Build Folder) |

**Note:** There's a difference:
- **Clean** (⌘ + Shift + K): Removes some cached files
- **Clean Build Folder** (Option + ⌘ + Shift + K): More thorough, removes all build artifacts

**For App Attest setup, use "Clean Build Folder" (the more thorough one).**

---

## ✅ Checklist After Enabling Capability

- [ ] Enabled App Attest in Apple Developer Portal
- [ ] Cleaned build folder in Xcode (Shift + ⌘ + K)
- [ ] Verified team is selected in Signing & Capabilities
- [ ] Built successfully (⌘ + B)
- [ ] Deployed to real device
- [ ] Checked logs for attestation success

---

## 🎯 Summary

**Fastest Way:**
1. Press **Shift + ⌘ + K** (Clean Build Folder)
2. Press **⌘ + B** (Build)
3. Press **⌘ + R** (Run)

That's it! Your project will be cleaned and rebuilt with the updated provisioning profile.

