#!/bin/bash
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e

echo "🔧 Setting up Development Team via CLI"
echo "======================================="
echo ""

TEAM_ID="9QB979GJ6G"
BUNDLE_ID="com.liglius.tunetown"

echo "Team ID: $TEAM_ID"
echo "Bundle ID: $BUNDLE_ID"
echo ""

# Update project.yml with team ID
echo "📝 Updating project.yml with team ID..."
sed -i '' "s/DEVELOPMENT_TEAM: \"\"/DEVELOPMENT_TEAM: \"$TEAM_ID\"/" project.yml

# Regenerate project
echo "🔄 Regenerating Xcode project..."
xcodegen generate

echo ""
echo "✅ Development team set in project configuration."
echo ""
echo "⚠️  Note: xcodebuild from CLI has limitations accessing Apple Developer accounts."
echo "   The team ID is now set, but you may need to:"
echo ""
echo "   1. Open TuneTown.xcodeproj in Xcode"
echo "   2. Go to Signing & Capabilities"
echo "   3. Ensure your team is selected (it should auto-select now)"
echo "   4. Xcode will create the provisioning profile for $BUNDLE_ID"
echo ""
echo "   After that, CLI builds should work with:"
echo "   scripts/ios/deploy_cli.sh"
echo ""
