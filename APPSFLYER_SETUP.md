# AppsFlyer SDK Integration Guide

This guide explains how to complete the AppsFlyer SDK integration for the TuneTown iOS app.

## ✅ What's Already Implemented

1. **IDFA Service** - Retrieves the Identifier for Advertisers (IDFA)
2. **AppsFlyer Service** - Complete service wrapper for AppsFlyer SDK
3. **App Integration** - Initialization code in `TuneTownApp.swift`
4. **User Identification** - Customer user ID (Supabase user ID) mapping
5. **Event Logging** - Purchase events and user events
6. **Info.plist** - Added `NSUserTrackingUsageDescription` for ATT permission

## 📦 Step 1: Add AppsFlyer SDK Dependency

AppsFlyer SDK needs to be added to your Xcode project. There are two options:

### Option A: CocoaPods (Recommended)

1. **Install CocoaPods** (if not already installed):
   ```bash
   sudo gem install cocoapods
   ```

2. **Navigate to project root**:
   ```bash
   cd /Users/liggles/Desktop/tunetown-ios
   ```

3. **Create Podfile** (if it doesn't exist):
   ```bash
   pod init
   ```

4. **Edit Podfile** to add AppsFlyer:
   ```ruby
   platform :ios, '16.4'
   
   target 'TuneTown' do
     use_frameworks!
     
     # Existing pods (if any)
     
     # AppsFlyer SDK
     pod 'AppsFlyerFramework', '~> 6.14'
   end
   ```

5. **Install the pod**:
   ```bash
   pod install
   ```

6. **Important**: From now on, open `TuneTown.xcworkspace` instead of `TuneTown.xcodeproj`

### Option B: Swift Package Manager (If Available)

If AppsFlyer releases an SPM package:

1. In Xcode, go to **File > Add Package Dependencies**
2. Enter the AppsFlyer SPM URL (check AppsFlyer documentation for the latest URL)
3. Add `AppsFlyerFramework` to your target

### Option C: Manual Framework Installation

1. Download the AppsFlyer framework from [AppsFlyer's website](https://dev.appsflyer.com/hc/docs/integrate-ios-sdk)
2. Drag and drop the framework into your Xcode project
3. Ensure "Copy items if needed" is checked
4. Add the framework to your target's "Frameworks, Libraries, and Embedded Content"

## 🔧 Step 2: Verify Integration

After adding the SDK:

1. **Open the project** in Xcode (use `.xcworkspace` if using CocoaPods)
2. **Build the project** (`Cmd + B`) to ensure there are no compilation errors
3. Check that `AppsFlyerLib` is properly imported

## ✅ Step 3: Configuration

The AppsFlyer configuration is already set up:

- **Dev Key**: `RRX94sE6M8cESRJAKuQ9x`
- **App ID**: `6745362633`
- **Debug Mode**: Enabled in DEBUG builds

These are configured in `TuneTown/Services/AppsFlyerService.swift`.

## 🧪 Step 4: Testing

### Test on Device

1. **Build and run** on a physical iOS device (simulator has limited IDFA support)
2. **Grant tracking permission** when prompted
3. **Check Xcode console** for AppsFlyer logs:
   - `✅ [AppsFlyerService] AppsFlyer SDK initialized`
   - `✅ [AppsFlyerService] AppsFlyer SDK started`
   - `✅ [AppsFlyerService] Customer User ID set: <user-id>`
   - Attribution data logs

### Test Attribution

1. **Create a test link** in AppsFlyer dashboard:
   - Use your App ID: `6745362633`
   - Add test parameters
   
2. **Open the link** on your test device
3. **Install and launch** the app
4. **Check console logs** for conversion data

### Verify Events

1. **Make a purchase** (buy a crate)
2. **Check console** for:
   - `💰 [AppsFlyerService] Purchase logged: <amount> USD`
   - `📊 [AppsFlyerService] Event logged: crate_purchased`

3. **Verify in AppsFlyer Dashboard**:
   - Go to AppsFlyer dashboard
   - Navigate to Events section
   - Look for your events (may take a few minutes)

## 📱 Step 5: View IDFA (For Testing)

1. **Open the app**
2. **Go to Settings** (tap profile icon → settings icon)
3. **Scroll to DEBUG section**
4. **Tap "Get"** next to IDFA (AppsFlyer)
5. **Grant tracking permission** if prompted
6. **Copy the IDFA** - you can use this for testing with AppsFlyer

## 🔍 Troubleshooting

### SDK Not Found Error

**Problem**: `No such module 'AppsFlyerLib'`

**Solution**:
1. Ensure you've added the AppsFlyer SDK (CocoaPods/SPM/Manual)
2. Clean build folder (`Shift + Cmd + K`)
3. Rebuild (`Cmd + B`)
4. If using CocoaPods, ensure you're opening `.xcworkspace`, not `.xcodeproj`

### IDFA Not Available

**Problem**: IDFA shows "Not available"

**Possible Causes**:
1. Running on simulator (limited IDFA support)
2. User denied tracking permission
3. Tracking disabled in Settings > Privacy > Tracking

**Solution**:
- Test on a real device
- Reset tracking permissions: Settings > Privacy > Tracking > Reset
- Reinstall the app

### Events Not Showing in Dashboard

**Problem**: Events logged but not visible in AppsFlyer dashboard

**Solutions**:
1. **Wait a few minutes** - Events may take time to appear
2. **Check debug mode** - Ensure `isDebug = true` in debug builds
3. **Verify SDK started** - Check console for "AppsFlyer SDK started"
4. **Check network** - Ensure device has internet connection
5. **Verify configuration** - Double-check dev key and app ID

### Attribution Not Working

**Problem**: Conversion data not received

**Solutions**:
1. **Use a real device** - Simulators have limited attribution support
2. **Check ATT permission** - User must grant tracking permission
3. **Verify test link** - Ensure AppsFlyer link is correctly formatted
4. **Wait for attribution** - First attribution can take time

## 📊 Key Features Implemented

### User Identification
- Customer User ID is set to Supabase user ID
- Automatically set when user logs in

### Event Tracking
- **Purchase Events**: Logged when users buy crates
- **User Events**: Logged when users identify/login
- **Custom Events**: Framework ready for additional events

### Attribution
- Conversion data received and logged
- Deep link support configured
- Organic vs non-organic install detection

## 🔐 Privacy & Compliance

- **ATT Permission**: Properly requested with user-friendly description
- **IDFA Usage**: Only collected after user consent
- **User Data**: Customer User ID used for attribution mapping

## 📝 Next Steps

1. **Add the SDK** using one of the methods above
2. **Build and test** on a real device
3. **Verify events** in AppsFlyer dashboard
4. **Test attribution** with a test link
5. **Monitor** your first installs and events

## 🆘 Need Help?

- [AppsFlyer iOS SDK Documentation](https://dev.appsflyer.com/hc/docs/integrate-ios-sdk)
- [AppsFlyer Testing Guide](https://support.appsflyer.com/hc/en-us/articles/360001559405-Testing-the-SDK-integration-for-marketers)
- Check Xcode console logs for detailed debugging information

