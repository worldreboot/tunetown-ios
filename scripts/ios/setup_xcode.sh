#!/bin/bash
# Xcode Project Setup Script for TuneTown iOS
# This script helps automate the creation of the Xcode project

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e  # Exit on error

echo "🎵 TuneTown iOS - Xcode Project Setup"
echo "======================================"
echo ""

# Check if we're in the right directory
if [ ! -d "TuneTown" ]; then
    echo "❌ Error: TuneTown directory not found."
    echo "Please run this script from the separate-ios directory."
    exit 1
fi

# Check if xcodegen is installed
if command -v xcodegen &> /dev/null; then
    echo "✅ xcodegen found"
    echo ""
    echo "Generating Xcode project using xcodegen..."
    
    if [ ! -f "project.yml" ]; then
        echo "❌ Error: project.yml not found."
        echo "Please ensure project.yml exists in the current directory."
        exit 1
    fi
    
    xcodegen generate
    
    if [ -f "TuneTown.xcodeproj/project.pbxproj" ]; then
        echo ""
        echo "✅ Xcode project generated successfully!"
        echo ""
        echo "Opening Xcode..."
        open TuneTown.xcodeproj
        echo ""
        echo "📝 Next steps:"
        echo "1. Wait for Xcode to resolve package dependencies (Supabase)"
        echo "2. Select a simulator or device"
        echo "3. Press Cmd+R to build and run"
    else
        echo "❌ Error: Project generation may have failed."
        exit 1
    fi
else
    echo "⚠️  xcodegen not found."
    echo ""
    echo "You have two options:"
    echo ""
    echo "Option 1: Install xcodegen (Recommended)"
    echo "  brew install xcodegen"
    echo "  Then run this script again."
    echo ""
    echo "Option 2: Manual setup"
    echo "  Please follow the instructions in XCODE_SETUP.md"
    echo "  for manually creating the project in Xcode."
    echo ""
    exit 1
fi
