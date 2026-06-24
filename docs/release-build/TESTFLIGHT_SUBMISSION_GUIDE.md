# TestFlight Submission Guide

This guide explains how to submit your TuneTown app to TestFlight for beta testing.

## Prerequisites

1. **Apple Developer Account** with App Store Connect access
2. **App Store Connect App** created (if not already created)
3. **Xcode** installed and signed in with your Apple ID
   - **Xcode 15+ recommended** for "TestFlight Internal Only" option (faster internal testing)
   - You have Xcode 16.2 ✅ (fully supports TestFlight Internal Only)
4. **Valid Distribution Certificate** and **Provisioning Profile** (Xcode can manage these automatically)

## Method 1: Using Xcode GUI (Recommended for First Time)

This is the easiest method and recommended if you're new to TestFlight submissions.

### Step 1: Open Your Project

```bash
# If you haven't generated the Xcode project yet:
xcodegen generate

# Open the project:
open TuneTown.xcodeproj
```

### Step 2: Configure Signing & Capabilities

1. In Xcode, select the **TuneTown** project in the navigator (top item)
2. Select the **TuneTown** target
3. Go to the **Signing & Capabilities** tab
4. Ensure:
   - ✅ **Automatically manage signing** is checked
   - ✅ **Team** is set to your Apple Developer team (Team ID: `9QB979GJ6G`)
   - ✅ **Bundle Identifier** is `com.liglius.tunetown`
   - ✅ **Provisioning Profile** shows "Xcode Managed Profile"

### Step 3: Set Build Configuration to Release

1. In the scheme selector (top toolbar), click on **TuneTown** > **Edit Scheme...**
2. Select **Run** in the left sidebar
3. Set **Build Configuration** to **Release**
4. Click **Close**

### Step 4: Archive the App

1. In Xcode menu: **Product** > **Destination** > **Any iOS Device (arm64)**
   - ⚠️ **Important:** Do NOT select a simulator or specific device
2. Go to **Product** > **Archive**
   - This will build and create an archive (may take a few minutes)
3. The **Organizer** window will open automatically when the archive completes

### Step 5: Upload to TestFlight

1. In the Organizer window, select your archive
2. Click **Distribute App**
3. **Choose the distribution method:**
   - **Option A (Recommended - Xcode 15+):** Select **"TestFlight Internal Only"** or **"TestFlight Internal Testing"**
     - This option is available in Xcode 15 and later (you have Xcode 16.2 ✅)
     - **Benefits:** Faster processing, designed specifically for internal testing, no external beta review needed
     - Click **Next** and follow the prompts
   - **Option B (Fallback):** If you only see **"App Store Connect"**, select that, then:
     - Click **Next**
     - Select **Upload** (not "Export" - that's for manual distribution)
     - Click **Next**
4. Review the app information and click **Next**
5. Review the distribution options:
   - ✅ **Upload your app's symbols** (recommended for crash reports)
   - ✅ **Manage Version and Build Number** (if you want Xcode to handle it)
6. Click **Upload**
7. Wait for the upload to complete (may take 5-15 minutes)

**Note:** The "TestFlight Internal Only" option (Xcode 15+) is the fastest and most direct method for internal testing. It bypasses external beta review requirements and processes builds more quickly since they're only intended for internal testers.

### Step 6: Process Build in App Store Connect

1. Go to [App Store Connect](https://appstoreconnect.apple.com)
2. Navigate to **My Apps** > **TuneTown**
3. Go to **TestFlight** tab
4. Wait for processing to complete (usually 10-30 minutes)
   - You'll see a yellow "Processing" status
   - When ready, it will show "Ready to Submit" or "Ready to Test"

### Step 7: Add TestFlight Testers

1. In the **TestFlight** tab, go to **Internal Testing** or **External Testing**
2. Click **+** to add testers
3. For **Internal Testing**: Add up to 100 team members
4. For **External Testing**: Add external testers (requires Beta App Review for first build)

---

## Method 2: Using Command Line (Automated)

Use the provided script for automated submission:

```bash
scripts/ios/submit_to_testflight.sh
```

This script will:
1. Archive your app
2. Export the archive
3. Upload to App Store Connect using `altool` or `xcrun altool`

See the script file for detailed usage instructions.

---

## Method 3: Using xcodebuild (Advanced)

If you prefer full control, you can use `xcodebuild` directly:

### Archive

```bash
xcodebuild archive \
  -project TuneTown.xcodeproj \
  -scheme TuneTown \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath ./build/TuneTown.xcarchive \
  CODE_SIGN_STYLE=Automatic \
  DEVELOPMENT_TEAM=9QB979GJ6G
```

### Export and Upload

```bash
# Export the archive
xcodebuild -exportArchive \
  -archivePath ./build/TuneTown.xcarchive \
  -exportPath ./build/export \
  -exportOptionsPlist config/export/ExportOptions.plist

# Upload using altool (requires App Store Connect API key)
xcrun altool --upload-app \
  --type ios \
  --file ./build/export/TuneTown.ipa \
  --apiKey YOUR_API_KEY \
  --apiIssuer YOUR_ISSUER_ID
```

---

## Important Notes

### Version and Build Numbers

- **Version** (CFBundleShortVersionString): User-facing version (e.g., "1.0.0")
- **Build** (CFBundleVersion): Must be unique and incrementing (e.g., "1", "2", "3")

You can set these in:
- `Info.plist` file
- Xcode project settings: **General** tab > **Identity** section

### App Store Connect Setup

Before your first submission, ensure:

1. **App is created in App Store Connect**
   - Go to App Store Connect > My Apps > "+" button
   - Fill in app information (name, primary language, bundle ID)
   - Bundle ID must match: `com.liglius.tunetown`

2. **App Information is complete**
   - App description
   - Privacy policy URL (required for TestFlight)
   - Screenshots (required for App Store, optional for TestFlight)

3. **TestFlight Information**
   - Beta app description
   - Feedback email
   - Marketing URL (optional)

### Common Issues

#### "No matching provisioning profile found"
- **Solution:** Ensure "Automatically manage signing" is enabled in Xcode
- Or manually download/install the correct provisioning profile from Apple Developer portal

#### "Invalid Bundle"
- **Solution:** Check that your Bundle ID matches exactly: `com.liglius.tunetown`
- Verify in Xcode: Project Settings > General > Bundle Identifier

#### "Missing Compliance"
- **Solution:** In App Store Connect, go to your app > App Privacy
- Answer the export compliance questions

#### "Processing Failed"
- **Solution:** Check the build logs in App Store Connect
- Common causes: Missing entitlements, invalid code signing, missing required capabilities

### Build Configuration

For TestFlight, always use:
- **Configuration:** Release
- **Destination:** Any iOS Device (arm64) - NOT a simulator
- **Code Signing:** Automatic (recommended) or Manual with Distribution certificate

---

## Quick Checklist

Before submitting:

- [ ] Project builds successfully in Release configuration
- [ ] Bundle ID is correct: `com.liglius.tunetown`
- [ ] Team ID is set: `9QB979GJ6G`
- [ ] App is archived (not just built)
- [ ] Archive is uploaded to App Store Connect
- [ ] Build is processing/completed in App Store Connect
- [ ] TestFlight testers are added
- [ ] Privacy policy URL is set (if required)

---

## After Submission

1. **Wait for Processing** (10-30 minutes typically)
2. **Check Email** for any issues from Apple
3. **Test the Build** yourself before distributing to testers
4. **Monitor Feedback** from testers in App Store Connect

---

## Next Steps

Once your build is ready in TestFlight:

1. **Internal Testing**: Share with your team immediately
2. **External Testing**: Submit for Beta App Review (first time only, then instant)
3. **Collect Feedback**: Use TestFlight feedback and crash reports
4. **Iterate**: Fix issues and submit new builds as needed

---

## Resources

- [App Store Connect](https://appstoreconnect.apple.com)
- [TestFlight Documentation](https://developer.apple.com/testflight/)
- [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)











