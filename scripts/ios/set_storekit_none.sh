#!/bin/bash
# Script to set StoreKit Configuration to "None" in Xcode scheme

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

SCHEME_NAME="TuneTown"
PROJECT_NAME="TuneTown"

# Find the scheme file
SCHEME_FILE=""
if [ -f "${PROJECT_NAME}.xcodeproj/xcshareddata/xcschemes/${SCHEME_NAME}.xcscheme" ]; then
    SCHEME_FILE="${PROJECT_NAME}.xcodeproj/xcshareddata/xcschemes/${SCHEME_NAME}.xcscheme"
    echo "✅ Found shared scheme: $SCHEME_FILE"
elif [ -f "${PROJECT_NAME}.xcodeproj/xcuserdata/$(whoami)/xcschemes/${SCHEME_NAME}.xcscheme" ]; then
    SCHEME_FILE="${PROJECT_NAME}.xcodeproj/xcuserdata/$(whoami)/xcschemes/${SCHEME_NAME}.xcscheme"
    echo "✅ Found user scheme: $SCHEME_FILE"
else
    echo "❌ Scheme file not found. Please generate the Xcode project first:"
    echo "   xcodegen generate"
    exit 1
fi

# Backup the scheme file
cp "$SCHEME_FILE" "${SCHEME_FILE}.backup"
echo "📦 Backed up scheme file to ${SCHEME_FILE}.backup"

# Remove StoreKitConfigurationFileReference if it exists
if grep -q "StoreKitConfigurationFileReference" "$SCHEME_FILE"; then
    echo "🔧 Removing StoreKitConfigurationFileReference..."
    # Use sed to remove the StoreKitConfigurationFileReference line and its container
    # This is a simple approach - for more complex cases, you might need to edit manually
    sed -i '' '/StoreKitConfigurationFileReference/d' "$SCHEME_FILE"
    echo "✅ Removed StoreKitConfigurationFileReference"
else
    echo "ℹ️  No StoreKitConfigurationFileReference found (already set to None or not configured)"
fi

echo ""
echo "✅ Done! StoreKit Configuration should now be set to 'None'"
echo ""
echo "To verify:"
echo "1. Open Xcode: open ${PROJECT_NAME}.xcodeproj"
echo "2. Go to: Product > Scheme > Edit Scheme..."
echo "3. Select 'Run' > 'Options' tab"
echo "4. Check that 'StoreKit Configuration' is set to 'None'"
echo ""
echo "If it's still not set correctly, you may need to set it manually in Xcode."
