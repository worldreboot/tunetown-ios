#!/bin/bash
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e

echo "🚀 CLI Deployment Script for TuneTown"
echo "======================================"
echo ""
echo "Note: Due to a known xcodebuild limitation with debug dylib signing,"
echo "this script will build the app and provide instructions for installation."
echo ""

# Check if device is connected
DEVICE_ID=$(/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -project TuneTown.xcodeproj -scheme TuneTown -showdestinations 2>&1 | grep -E "platform:iOS.*name:" | grep -v "Simulator" | head -1 | awk -F'id:' '{print $2}' | awk '{print $1}')

if [ -z "$DEVICE_ID" ]; then
    echo "❌ No physical iOS device detected."
    echo "Please connect your iPhone via USB and ensure it's trusted."
    exit 1
fi

echo "✅ Device detected: $DEVICE_ID"
echo ""

# Build without code signing (to avoid debug dylib issue)
echo "📦 Building app (without code signing)..."
/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild \
    -project TuneTown.xcodeproj \
    -scheme TuneTown \
    -destination "id=$DEVICE_ID" \
    CODE_SIGNING_ALLOWED=NO \
    build

if [ $? -ne 0 ]; then
    echo "❌ Build failed."
    exit 1
fi

echo ""
echo "✅ Build succeeded!"
echo ""

# Find the app bundle
APP_PATH=$(find ~/Library/Developer/Xcode/DerivedData/TuneTown-*/Build/Products/Debug-iphoneos -name "TuneTown.app" -type d | head -n 1)

if [ -z "$APP_PATH" ]; then
    echo "❌ App bundle not found."
    exit 1
fi

echo "📱 App bundle found at: $APP_PATH"
echo ""

# Remove debug dylib if it exists
if [ -f "$APP_PATH/TuneTown.debug.dylib" ]; then
    echo "🗑️  Removing debug dylib..."
    rm "$APP_PATH/TuneTown.debug.dylib"
fi

echo ""
echo "⚠️  IMPORTANT: Due to command-line code signing limitations,"
echo "   you'll need to install this app using Xcode's GUI:"
echo ""
echo "   1. Open TuneTown.xcodeproj in Xcode"
echo "   2. Select your iPhone from the device menu (top toolbar)"
echo "   3. Press Cmd+R to build and run"
echo ""
echo "   OR use Xcode's Product > Destination menu to select your device"
echo "   and then Product > Run (Cmd+R)"
echo ""
echo "The app is already built and ready at:"
echo "$APP_PATH"
echo ""
echo "Alternatively, if you have ios-deploy installed:"
echo "   brew install ios-deploy"
echo "   ios-deploy --bundle \"$APP_PATH\" --debug --no-wifi"
echo ""
