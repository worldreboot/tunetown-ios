#!/bin/bash
# Script to build and deploy TuneTown to a connected iPhone

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e

echo "📱 TuneTown iOS - Device Deployment"
echo "===================================="
echo ""

# Check if we're in the right directory
if [ ! -f "TuneTown.xcodeproj/project.pbxproj" ]; then
    echo "❌ Error: TuneTown.xcodeproj not found."
    echo "Please run this script from the project root directory."
    exit 1
fi

# Check for connected devices
echo "🔍 Checking for connected devices..."
DEVICES=$(/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -project TuneTown.xcodeproj -scheme TuneTown -showdestinations 2>&1 | grep -E "platform:iOS.*name:" | grep -v "Simulator\|placeholder" || true)

if [ -z "$DEVICES" ]; then
    echo "⚠️  No physical iOS device detected."
    echo ""
    echo "Please ensure:"
    echo "1. Your iPhone is connected via USB"
    echo "2. Your iPhone is unlocked"
    echo "3. You've trusted this computer on your iPhone (Settings > General > VPN & Device Management)"
    echo ""
    read -p "Press Enter to continue anyway, or Ctrl+C to exit..."
else
    echo "✅ Found device(s):"
    echo "$DEVICES"
    echo ""
fi

# Check for development team
echo "🔍 Checking code signing setup..."
TEAM=$(/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -project TuneTown.xcodeproj -target TuneTown -showBuildSettings 2>&1 | grep "DEVELOPMENT_TEAM" | head -1 | awk '{print $3}' || echo "")

if [ -z "$TEAM" ] || [ "$TEAM" == '""' ]; then
    echo "⚠️  No development team configured."
    echo ""
    echo "To set up code signing:"
    echo "1. Open TuneTown.xcodeproj in Xcode"
    echo "2. Select the TuneTown project in the navigator"
    echo "3. Select the TuneTown target"
    echo "4. Go to 'Signing & Capabilities' tab"
    echo "5. Check 'Automatically manage signing'"
    echo "6. Select your Team (sign in with Apple ID if needed)"
    echo ""
    echo "Or run: open TuneTown.xcodeproj"
    echo ""
    read -p "Press Enter to continue with automatic team selection, or Ctrl+C to exit..."
fi

# Build for device
echo ""
echo "🔨 Building for iOS device..."
/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild \
    -project TuneTown.xcodeproj \
    -scheme TuneTown \
    -sdk iphoneos \
    -destination 'generic/platform=iOS' \
    -allowProvisioningUpdates \
    -allowProvisioningDeviceRegistration \
    CODE_SIGN_STYLE=Automatic \
    clean build

if [ $? -ne 0 ]; then
    echo ""
    echo "❌ Build failed. Please check the errors above."
    echo ""
    echo "Common issues:"
    echo "- Sign in to Xcode with your Apple ID (Xcode > Settings > Accounts)"
    echo "- Ensure your device is connected and trusted"
    echo "- Check that 'Automatically manage signing' is enabled in Xcode"
    exit 1
fi

echo ""
echo "✅ Build successful!"
echo ""

# Try to install
echo "📲 Attempting to install on device..."
/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild \
    -project TuneTown.xcodeproj \
    -scheme TuneTown \
    -sdk iphoneos \
    -destination 'generic/platform=iOS' \
    -allowProvisioningUpdates \
    -allowProvisioningDeviceRegistration \
    CODE_SIGN_STYLE=Automatic \
    install

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Installation successful!"
    echo ""
    echo "📱 On your iPhone:"
    echo "1. Go to Settings > General > VPN & Device Management"
    echo "2. Tap on your developer certificate"
    echo "3. Tap 'Trust [Your Name]'"
    echo "4. The TuneTown app should now appear on your home screen"
else
    echo ""
    echo "⚠️  Automatic installation failed."
    echo ""
    echo "You can install manually:"
    echo "1. Open TuneTown.xcodeproj in Xcode"
    echo "2. Select your iPhone from the device menu (top toolbar)"
    echo "3. Press Cmd+R or click the Play button"
    echo ""
    echo "Or use Xcode's Window > Devices and Simulators to install the .app file"
fi

echo ""
echo "✨ Done!"
