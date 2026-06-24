#!/bin/bash
# Quick script to help set up code signing

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

echo "Setting up code signing for TuneTown..."
echo ""

# Open Xcode to configure signing
open TuneTown.xcodeproj

echo "In Xcode:"
echo "1. Select 'TuneTown' project (top item in navigator)"
echo "2. Select 'TuneTown' target"
echo "3. Go to 'Signing & Capabilities' tab"
echo "4. Check 'Automatically manage signing'"
echo "5. Select your Team (or sign in with Apple ID)"
echo ""
echo "Then run: scripts/ios/deploy_to_device.sh"
