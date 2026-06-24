#!/bin/bash
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e

echo "🔨 Building app (without code signing)..."
/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild \
    -project TuneTown.xcodeproj \
    -scheme TuneTown \
    -sdk iphoneos \
    -destination 'generic/platform=iOS' \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    build

APP_PATH=$(find ~/Library/Developer/Xcode/DerivedData/TuneTown-*/Build/Products/Debug-iphoneos -name "TuneTown.app" -type d 2>/dev/null | head -1)

if [ -z "$APP_PATH" ]; then
    echo "❌ App not found!"
    exit 1
fi

echo "🗑️  Removing debug dylib..."
rm -f "$APP_PATH/TuneTown.debug.dylib"

echo "✍️  Signing app..."
/usr/bin/codesign --force \
    --sign "Apple Development: Naween Ahsan (9QB979GJ6G)" \
    --entitlements <(/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -project TuneTown.xcodeproj -target TuneTown -showBuildSettings 2>&1 | grep "CODE_SIGN_ENTITLEMENTS" | awk '{print $3}' | xargs cat 2>/dev/null || echo "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict></dict></plist>") \
    "$APP_PATH"

echo "✅ App signed successfully!"
echo "📱 App location: $APP_PATH"
echo ""
echo "To install, use Xcode's Devices window or:"
echo "xcrun devicectl device install app --device <device-id> \"$APP_PATH\""
