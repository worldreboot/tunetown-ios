#!/bin/bash
# Force refresh provisioning profile by deleting cached data

echo "🗑️  Clearing cached provisioning profiles..."
rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/* 2>/dev/null

echo "🗑️  Clearing Xcode derived data..."
rm -rf ~/Library/Developer/Xcode/DerivedData/* 2>/dev/null

echo "✅ Cleanup complete!"
echo ""
echo "Next steps:"
echo "1. Reopen Xcode"
echo "2. Go to Signing & Capabilities tab"
echo "3. Uncheck 'Automatically manage signing'"
echo "4. Wait 5 seconds"
echo "5. Re-check 'Automatically manage signing'"
echo "6. Wait for Xcode to generate new profile"
echo "7. Build again (⌘ + B)"

