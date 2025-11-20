# Xcode Project Setup Guide

This guide will help you convert the Swift source files into a working Xcode project.

## Option 1: Using XcodeGen (Recommended - Automated)

If you have `xcodegen` installed, this is the fastest way:

### Prerequisites
```bash
# Install xcodegen if you don't have it
brew install xcodegen
```

### Steps
1. Open Terminal in the `separate-ios` directory
2. Run:
   ```bash
   xcodegen generate
   ```
3. This will create `TuneTown.xcodeproj`
4. Open the project:
   ```bash
   open TuneTown.xcodeproj
   ```

## Option 2: Manual Setup in Xcode (If you don't have xcodegen)

### Step 1: Create New Xcode Project

1. Open **Xcode** on your Mac
2. Choose **File > New > Project** (or press `Cmd + Shift + N`)
3. Select **iOS > App**
4. Click **Next**
5. Configure:
   - **Product Name**: `TuneTown`
   - **Team**: Select your Apple Developer team (or leave blank for personal development)
   - **Organization Identifier**: `com.tunetown` (or your own)
   - **Interface**: **SwiftUI**
   - **Language**: **Swift**
   - **Storage**: Choose any (CloudKit optional)
   - **Include Tests**: Optional
6. Choose a location to save the project
7. Click **Create**

### Step 2: Replace Default Files

1. In Xcode, locate these default files in the Project Navigator:
   - `TuneTownApp.swift`
   - `ContentView.swift`

2. **Delete** these default files (Right-click > Delete > Move to Trash)

3. **Import your source files**:
   - In Finder, navigate to the `separate-ios/TuneTown` folder
   - Select all folders: `App`, `Models`, `Services`, `ViewModels`, `Views`
   - Drag and drop them into Xcode's Project Navigator (left sidebar)
   - When prompted:
     - ✅ Check "Copy items if needed" (if you want copies)
     - ✅ Check "Create groups" (not folder references)
     - ✅ Select "TuneTown" target
     - Click **Finish**

### Step 3: Add Supabase Package Dependency

1. In Xcode, select your project in the Navigator (top item)
2. Select the **TuneTown** target
3. Go to the **Package Dependencies** tab
4. Click the **+** button
5. In the search field, enter: `https://github.com/supabase/supabase-swift`
6. Select the package and click **Add Package**
7. Choose version **2.0.0** or later
8. Select **Supabase** from the products list
9. Click **Add Package**

### Step 4: Configure Info.plist (If needed)

1. In the Project Navigator, find or create `Info.plist`
2. If it doesn't exist, create it:
   - Right-click on the TuneTown folder > **New File**
   - Choose **Property List**
   - Name it `Info.plist`

3. Add these required keys (if not already present):
   ```xml
   <key>NSPhotoLibraryUsageDescription</key>
   <string>We need access to your photo library to set your profile picture.</string>
   <key>NSPhotoLibraryAddUsageDescription</key>
   <string>We need access to save images to your photo library.</string>
   ```

### Step 5: Configure Build Settings

1. Select your project in Navigator
2. Select the **TuneTown** target
3. Go to **Build Settings** tab
4. Search for "Swift Language Version" and ensure it's set to **Swift 5.9** or later
5. Search for "Deployment Target" and set iOS to **17.0** or your minimum target

### Step 6: Set the Main Entry Point

1. Ensure `TuneTownApp.swift` exists in the `App` folder
2. Verify it has the `@main` attribute (it should already)

### Step 7: Build and Run

1. Select a simulator or device from the scheme selector (top toolbar)
2. Press **Cmd + R** to build and run
3. Fix any import or compilation errors if they appear

## Option 3: Using a Shell Script (Semi-Automated)

If you prefer a script, you can create a setup script:

```bash
#!/bin/bash
# Save this as setup_xcode.sh in separate-ios directory

echo "Creating Xcode project structure..."

# Check if xcodegen is installed
if command -v xcodegen &> /dev/null; then
    echo "Using xcodegen to generate project..."
    xcodegen generate
    open TuneTown.xcodeproj
else
    echo "xcodegen not found. Please install it with: brew install xcodegen"
    echo "Or follow the manual setup instructions in XCODE_SETUP.md"
fi
```

## Troubleshooting

### Common Issues

1. **"Cannot find 'Supabase' in scope"**
   - Ensure you've added the Supabase package (Step 3 above)
   - Clean build folder: **Product > Clean Build Folder** (Cmd + Shift + K)
   - Build again: **Product > Build** (Cmd + B)

2. **"No such module 'PhotosUI'"**
   - This is a system framework, should be available in iOS 14+
   - Check your deployment target is iOS 17.0 or lower

3. **Missing Info.plist warnings**
   - Create Info.plist as described in Step 4
   - Or remove the INFOPLIST_FILE setting from Build Settings if using Xcode's default location

4. **Build errors about file structure**
   - Ensure all files are added to the target (check File Inspector > Target Membership)
   - Make sure files are in "groups" not "folder references" (blue folders vs yellow)

5. **Package resolution issues**
   - Go to **File > Packages > Reset Package Caches**
   - Then **File > Packages > Resolve Package Versions**

## Verification Checklist

- [ ] All Swift files are visible in Project Navigator
- [ ] Supabase package is listed under Package Dependencies
- [ ] TuneTown target has all files included (check Build Phases > Compile Sources)
- [ ] Info.plist exists with necessary permissions
- [ ] Project builds without errors (Cmd + B)
- [ ] App runs in simulator (Cmd + R)

## Next Steps

After the project is set up:

1. Configure your Supabase credentials in `SupabaseManager.swift` (if needed)
2. Set up your signing certificate for device testing
3. Test the app in the simulator
4. Continue development from Xcode

