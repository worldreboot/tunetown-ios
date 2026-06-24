#!/bin/bash
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e

echo "🚀 CLI Deployment Script for TuneTown"
echo "======================================"
echo ""

# Important: This script assumes you've already configured signing in Xcode.
# If you regenerate the project with xcodegen, you'll need to reconfigure signing in Xcode.

# Check if device is connected
DEVICE_INFO=$(/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -project TuneTown.xcodeproj -scheme TuneTown -showdestinations 2>&1 | grep -E "platform:iOS.*name:" | grep -v "Simulator" | head -1)

if [ -z "$DEVICE_INFO" ]; then
    echo "❌ No physical iOS device detected."
    echo "Please connect your iPhone via USB and ensure it's trusted."
    exit 1
fi

DEVICE_ID=$(echo "$DEVICE_INFO" | awk -F'id:' '{print $2}' | awk '{print $1}')
DEVICE_NAME=$(echo "$DEVICE_INFO" | awk -F'name:' '{print $2}' | tr -d ' ,}')

echo "✅ Device detected: $DEVICE_NAME ($DEVICE_ID)"
echo ""

# Build with automatic signing (Xcode should handle provisioning)
echo "📦 Building and installing app..."
echo "   (This may take a minute...)"
echo ""

/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild \
    -project TuneTown.xcodeproj \
    -scheme TuneTown \
    -destination "id=$DEVICE_ID" \
    -allowProvisioningUpdates \
    -allowProvisioningDeviceRegistration \
    build install

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ Build and installation succeeded!"
    echo "   The app should now be on your iPhone."
else
    echo ""
    echo "❌ Build/installation failed."
    echo ""
    echo "If you see signing errors, try:"
    echo "  1. Open TuneTown.xcodeproj in Xcode"
    echo "  2. Go to Signing & Capabilities"
    echo "  3. Ensure your team is selected"
    echo "  4. Then run this script again"
    exit 1
fi
