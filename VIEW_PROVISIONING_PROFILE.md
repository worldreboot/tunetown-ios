# Where to View Provisioning Profile

## Location 1: In Xcode (Easiest)

### Step-by-Step:

1. **In Xcode, go to Signing & Capabilities tab** (where the error is)

2. **Find "Provisioning Profile"** section
   - It shows "Xcode Managed Profile" with an **information icon (ℹ️)** next to it

3. **Click the information icon (ℹ️)**
   - This opens a pop-up window showing profile details
   - It will show:
     - Profile name: "iOS Team Provisioning Profile: com.liglius.tunetown"
     - Creation date and expiration
     - Included capabilities
     - **Entitlements section** (showing what's included vs missing)
     - Devices included

This is the quickest way to see what entitlements are in the profile.

---

## Location 2: Apple Developer Portal (Web)

### Step-by-Step:

1. **Go to:** https://developer.apple.com/account/resources/profiles/list

2. **Sign in** with your Apple Developer account

3. **Look for profiles containing:**
   - `com.liglius.tunetown`
   - Or search for "Team Provisioning Profile"

4. **Click on the profile** to view details:
   - Profile name
   - App ID it's associated with
   - Capabilities included
   - Expiration date

**Note:** Since you're using "Automatically manage signing", Xcode creates these profiles automatically. You might see multiple profiles or it might be hidden from manual view.

---

## Location 3: Local Filesystem (Advanced)

### Step-by-Step:

1. **Open Finder**

2. **Press** `⌘ + Shift + G` (Go to Folder)

3. **Enter this path:**
   ```
   ~/Library/MobileDevice/Provisioning Profiles
   ```

4. **Look for files ending in** `.mobileprovision`

5. **Right-click a file → "Open With → TextEdit"**
   - You'll see XML data including entitlements

**Note:** These files are managed automatically by Xcode. Don't manually edit or delete them - let Xcode handle it.

---

## Location 4: Xcode Report Navigator (Detailed Errors)

### Step-by-Step:

1. **In Xcode, open the Report Navigator:**
   - Click the **Report Navigator icon** (📊) in the left sidebar
   - Or press `⌘ + 9`

2. **Look for recent build reports**

3. **Find the signing error** in the report

4. **Expand it** to see detailed provisioning profile information

This shows more technical details about what went wrong.

---

## 🎯 What to Look For

When viewing the profile, check:

### ✅ What SHOULD be there:
- `com.apple.developer.devicecheck.app-attest` entitlement
- Your App ID: `com.liglius.tunetown`
- Your Team ID
- Expiration date (shouldn't be expired)

### ❌ What's currently MISSING (causing the error):
- `com.apple.developer.devicecheck.app-attest` entitlement

---

## 🔧 Quick Check in Xcode

**Fastest way right now:**

1. In **Signing & Capabilities** tab
2. Click the **ℹ️ info icon** next to "Xcode Managed Profile"
3. Look at the **"Entitlements"** section in the pop-up
4. You'll see:
   - **"7 Included"** entitlements
   - **"1 Missing"** in red: `com.apple.developer.devicecheck.app-attest`

This confirms the profile doesn't have the App Attest entitlement.

---

## 📋 Next Steps After Viewing

Once you see the profile details:

1. **Verify the profile is missing the entitlement** (confirm the error)

2. **Check Apple Developer Portal:**
   - Ensure "App Attest" capability is enabled for your App ID
   - Wait 5-10 minutes for changes to propagate

3. **Force Xcode to regenerate:**
   - Uncheck/recheck "Automatically manage signing"
   - Or delete the profile and let Xcode create a new one

4. **Check the new profile:**
   - Click the ℹ️ icon again
   - Verify `app-attest` is now in "Included Entitlements"

---

## 🎯 Summary

**Easiest Method:** Click the ℹ️ icon next to "Xcode Managed Profile" in Signing & Capabilities tab.

This shows you exactly what entitlements are included vs missing in the current profile.

