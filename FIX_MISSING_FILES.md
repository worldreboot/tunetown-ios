# Fix: "Cannot find 'AppDelegate' / 'AppsFlyerService'" Errors

## 🔍 Root Cause

**The Problem**: The files `AppDelegate.swift` and `AppsFlyerService.swift` exist on disk but are **NOT registered in the Xcode project**.

When I checked:
- ✅ Files exist: `TuneTown/App/AppDelegate.swift` and `TuneTown/Services/AppsFlyerService.swift`
- ❌ Files NOT in project: They don't appear in `TuneTown.xcodeproj/project.pbxproj`

This means Xcode doesn't know about these files, so Swift can't find them during compilation.

---

## ✅ Solution Options

### Option 1: Regenerate Project with XcodeGen (Recommended)

Since you're using XcodeGen (`project.yml`), regenerate the project to pick up the new files:

```bash
cd /Users/liggles/Desktop/tunetown-ios

# Install xcodegen if not already installed
brew install xcodegen

# Regenerate the Xcode project
xcodegen generate

# Open the regenerated project
open TuneTown.xcodeproj
```

This should automatically include all `.swift` files in the `TuneTown` directory.

---

### Option 2: Manually Add Files in Xcode

1. **Open Xcode** with `TuneTown.xcodeproj`
2. **Right-click** on the `TuneTown` folder in Project Navigator
3. **Select** "Add Files to 'TuneTown'..."
4. **Navigate to** and select:
   - `TuneTown/App/AppDelegate.swift`
   - `TuneTown/Services/AppsFlyerService.swift`
5. **Ensure**:
   - ✅ "Copy items if needed" is **UNCHECKED** (files already in place)
   - ✅ "Create groups" is selected
   - ✅ "Add to targets: TuneTown" is **CHECKED**
6. Click **"Add"**
7. **Clean and rebuild**: Product → Clean Build Folder (⇧⌘K), then Build (⌘B)

---

### Option 3: Add Missing Framework Dependency

**Also Important**: The `AppsFlyerService.swift` file imports `AppsFlyerLib`, but AppsFlyer framework might not be linked.

**If using CocoaPods**:
1. Create/update `Podfile`:
   ```ruby
   platform :ios, '16.4'
   
   target 'TuneTown' do
     use_frameworks!
     pod 'AppsFlyerFramework', '~> 6.14'
   end
   ```

2. Install:
   ```bash
   pod install
   ```

3. **Important**: Open `TuneTown.xcworkspace` (not `.xcodeproj`) after this

**If using Swift Package Manager**:
- Add AppsFlyer package in Xcode: File → Add Package Dependencies
- URL: Check AppsFlyer documentation for SPM URL

---

## 🎯 Quick Fix Steps

**Fastest Solution**:

1. **In Xcode**:
   - Select `TuneTown` project in Navigator
   - Right-click → "Add Files to 'TuneTown'..."
   - Select both `AppDelegate.swift` and `AppsFlyerService.swift`
   - ✅ Check "Add to targets: TuneTown"
   - Click "Add"

2. **If AppsFlyer Framework Missing**:
   - Check if `import AppsFlyerLib` compiles
   - If not, add AppsFlyer framework (CocoaPods or SPM)

3. **Clean Build**:
   - Product → Clean Build Folder (⇧⌘K)
   - Product → Build (⌘B)

---

## ✅ Verification

After fixing, you should see:
- ✅ No "Cannot find 'AppDelegate'" error
- ✅ No "Cannot find 'AppsFlyerService'" error
- ✅ Project builds successfully

---

## 📋 Summary

**Root Cause**: Files exist but aren't in Xcode project  
**Fix**: Add files to Xcode project (or regenerate with XcodeGen)  
**Also Check**: AppsFlyer framework must be installed/linked

