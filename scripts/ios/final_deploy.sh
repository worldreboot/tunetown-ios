#!/bin/bash
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e

echo "📱 TuneTown - Command Line Deployment"
echo "======================================"
echo ""

# Check for device
echo "🔍 Checking for connected device..."
DEVICE_INFO=$(/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -project TuneTown.xcodeproj -scheme TuneTown -showdestinations 2>&1 | grep -E "platform:iOS.*id:" | grep -v "Simulator\|placeholder" | head -1)

if [ -z "$DEVICE_INFO" ] || echo "$DEVICE_INFO" | grep -q "placeholder"; then
    echo "⚠️  No physical device detected."
    echo ""
    echo "Please ensure:"
    echo "1. iPhone is connected via USB"
    echo "2. iPhone is unlocked"
    echo "3. You've trusted this computer on your iPhone"
    echo ""
    echo "Then run this script again."
    exit 1
fi

DEVICE_ID=$(echo "$DEVICE_INFO" | sed -n 's/.*id:\([^,}]*\).*/\1/p')
echo "✅ Found device: $DEVICE_ID"
echo ""

# Build and install using xcodebuild install
echo "🔨 Building and installing on device..."
echo "(This may take a few minutes...)"
echo ""

/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild \
    -project TuneTown.xcodeproj \
    -scheme TuneTown \
    -sdk iphoneos \
    -destination "id=$DEVICE_ID" \
    -allowProvisioningUpdates \
    -allowProvisioningDeviceRegistration \
    install 2>&1 | tee /tmp/xcodebuild_install.log

if [ ${PIPESTATUS[0]} -eq 0 ]; then
    echo ""
    echo "✅ Installation successful!"
    echo ""
    echo "📱 On your iPhone:"
    echo "1. Go to Settings > General > VPN & Device Management"
    echo "2. Tap on your developer certificate (Naween Ahsan)"
    echo "3. Tap 'Trust Naween Ahsan'"
    echo "4. The TuneTown app should now appear on your home screen"
else
    echo ""
    echo "❌ Installation failed. Checking logs..."
    echo ""
    if grep -q "errSecInternalComponent" /tmp/xcodebuild_install.log; then
        echo "⚠️  Code signing error detected."
        echo ""
        echo "This is a known issue with command-line signing."
        echo "Please use Xcode's GUI instead:"
        echo "1. Open TuneTown.xcodeproj in Xcode"
        echo "2. Select your iPhone from the device menu"
        echo "3. Press Cmd+R to build and install"
    else
        echo "Check the error messages above for details."
    fi
fi
