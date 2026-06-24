# AppsFlyer Integration - Quick Start

## 🚀 Quick Setup (5 minutes)

### 1. Add AppsFlyer SDK via CocoaPods

```bash
cd /Users/liggles/Desktop/tunetown-ios

# Create Podfile if it doesn't exist
pod init

# Edit Podfile and add:
# pod 'AppsFlyerFramework', '~> 6.14'

# Install
pod install
```

**Important**: After `pod install`, always open `TuneTown.xcworkspace` (not `.xcodeproj`)

### 2. Build and Run

1. Open `TuneTown.xcworkspace` in Xcode
2. Build (`Cmd + B`) - should compile successfully
3. Run on a **real iOS device** (not simulator - IDFA requires real device)

### 3. Test

1. **Launch app** - You'll be prompted for tracking permission
2. **Grant permission** - Tap "Allow" when asked
3. **Check console** - You should see:
   ```
   ✅ [AppsFlyerService] AppsFlyer SDK initialized
   ✅ [AppsFlyerService] AppsFlyer SDK started
   ✅ [AppsFlyerService] Customer User ID set: <your-user-id>
   ```

4. **View IDFA**:
   - Go to Settings in app
   - Scroll to DEBUG section
   - Tap "Get" next to IDFA
   - Copy the IDFA for testing

## ✅ What's Already Done

- ✅ IDFA retrieval service
- ✅ AppsFlyer service wrapper
- ✅ SDK initialization code
- ✅ User identification (customer user ID)
- ✅ Purchase event logging
- ✅ ATT permission request
- ✅ Deep link handling

## 📋 Configuration

- **Dev Key**: `RRX94sE6M8cESRJAKuQ9x` (already configured)
- **App ID**: `6745362633` (already configured)
- **Debug Mode**: Enabled for testing

## 🧪 Testing Checklist

- [ ] SDK compiles without errors
- [ ] App launches and requests tracking permission
- [ ] IDFA is displayed in Settings → DEBUG
- [ ] Purchase events are logged (buy a crate)
- [ ] Check AppsFlyer dashboard for events (may take a few minutes)

## 📖 Full Documentation

See [APPSFLYER_SETUP.md](./APPSFLYER_SETUP.md) for detailed instructions and troubleshooting.

