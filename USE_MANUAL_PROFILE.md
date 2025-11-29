# Using Manual Provisioning Profile

## 🔍 What You're Seeing

The profiles you see in the portal are:
- `*[expo] com.liglius.tunetown AppStore` - For App Store distribution
- `*[expo] com.liglius.tunetown AdHoc` - For Ad Hoc distribution

**Problem:** These are **NOT Development profiles** - they're for distribution.

For local development, you need a **Development** profile.

---

## ✅ Solution: Create/Use Development Profile

### Option 1: Check if Development Profile Exists

1. **In the portal, look for a profile with:**
   - **TYPE:** "Development" (not "App Store" or "Ad Hoc")
   - **NAME:** Contains `com.liglius.tunetown`
   - **PLATFORM:** iOS

2. **If you see one:**
   - Click on it
   - Click "Download" button
   - Save the `.mobileprovision` file
   - Go to Step 2 below

3. **If you DON'T see a Development profile:**
   - You need to create one (see Option 2)

---

### Option 2: Create New Development Profile

1. **In the portal, click the "+" button** (top right, next to "Profiles")

2. **Select:**
   - **Type:** "iOS App Development"
   - Click "Continue"

3. **Select App ID:**
   - Choose: `com.liglius.tunetown`
   - Click "Continue"

4. **Select Certificates:**
   - Choose your "Apple Development" certificate
   - Click "Continue"

5. **Select Devices:**
   - Choose your iPhone/iPad (the device you want to test on)
   - Click "Continue"

6. **Name the Profile:**
   - Example: "TuneTown Development"
   - Click "Generate"

7. **Download the Profile:**
   - Click "Download" button
   - Save the `.mobileprovision` file

---

## 📥 Step 2: Install Profile in Xcode

### Method A: Double-Click to Install

1. **Find the downloaded `.mobileprovision` file** (usually in Downloads)
2. **Double-click it**
   - macOS will install it automatically
   - It goes to: `~/Library/MobileDevice/Provisioning Profiles/`

### Method B: Drag into Xcode

1. **Open Xcode**
2. **Go to:** Xcode → Settings → Accounts
3. **Select your Apple ID**
4. **Click "Download Manual Profiles"**
5. **Or drag the `.mobileprovision` file** into Xcode

---

## ⚙️ Step 3: Use Manual Profile in Xcode

1. **In Xcode, go to Signing & Capabilities tab**

2. **Uncheck "Automatically manage signing"**

3. **Under "Provisioning Profile":**
   - Click the dropdown
   - Select the profile you just downloaded/created
   - It should show: "TuneTown Development" or similar

4. **Verify:**
   - Team is selected (should be "Naween Ahsan")
   - Bundle Identifier matches: `com.liglius.tunetown`
   - Signing Certificate shows: "Apple Development"

5. **Build** (⌘ + B)

---

## ⚠️ Important: Check Profile Has App Attest

**Before using a manual profile, verify it includes App Attest:**

### How to Check:

1. **Download the profile** (`.mobileprovision` file)

2. **Open it in a text editor:**
   - Right-click → "Open With" → TextEdit
   - Or use Terminal:
     ```bash
     cat ~/Downloads/YourProfile.mobileprovision
     ```

3. **Search for:** `app-attest`
   - If you see `com.apple.developer.devicecheck.app-attest`, ✅ it's included
   - If you don't see it, ❌ the profile doesn't have App Attest

4. **If the profile doesn't have App Attest:**
   - You need to ensure "App Attest" capability is enabled in the App ID first
   - Then create a NEW profile (profiles created before enabling the capability won't have it)

---

## 🎯 Recommended Approach

### For Development (Right Now):

1. **Create a NEW Development profile:**
   - Go to portal → Profiles → "+" button
   - Select "iOS App Development"
   - Select App ID: `com.liglius.tunetown`
   - Select certificate and devices
   - Generate and download

2. **Verify App Attest is enabled in App ID:**
   - Go to Identifiers → `com.liglius.tunetown` → Edit
   - Check "App Attest" is enabled
   - Save

3. **Install profile in Xcode:**
   - Double-click the downloaded `.mobileprovision` file

4. **Use manual signing:**
   - Uncheck "Automatically manage signing"
   - Select the new Development profile
   - Build

---

## 🚨 If Profile Still Doesn't Have App Attest

**The profile won't have App Attest if:**
- The App ID didn't have App Attest enabled when the profile was created
- The profile is old (created before enabling the capability)

**Solution:**
1. Ensure App Attest is enabled in App ID (portal)
2. **Delete the old profile** (if it exists)
3. **Create a NEW profile** (this will include App Attest)
4. Download and use the new profile

---

## 📋 Quick Checklist

- [ ] App Attest enabled in App ID (portal) ✅
- [ ] Development profile exists or created
- [ ] Profile downloaded (`.mobileprovision` file)
- [ ] Profile installed (double-clicked)
- [ ] Xcode: Unchecked "Automatically manage signing"
- [ ] Xcode: Selected manual profile from dropdown
- [ ] Build succeeds (⌘ + B)

---

## 🎯 Summary

**Yes, you can use a manual profile!** But:

1. **You need a Development profile** (not App Store/Ad Hoc)
2. **The profile must be created AFTER App Attest is enabled** in the App ID
3. **Download and install the profile**, then select it manually in Xcode

This bypasses Xcode's automatic signing and gives you direct control over which profile to use.

