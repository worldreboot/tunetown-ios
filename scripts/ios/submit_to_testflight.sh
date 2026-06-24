#!/bin/bash
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

set -e

echo "🚀 TuneTown - TestFlight Submission Script"
echo "=========================================="
echo ""

# Configuration
PROJECT_NAME="TuneTown"
SCHEME="TuneTown"
BUNDLE_ID="com.liglius.tunetown"
TEAM_ID="5X83WQBKD2"
ARCHIVE_PATH="./build/${PROJECT_NAME}.xcarchive"
EXPORT_PATH="./build/export"
EXPORT_OPTIONS_PLIST="./config/export/ExportOptions.plist"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check if Xcode project exists
if [ ! -f "${PROJECT_NAME}.xcodeproj/project.pbxproj" ]; then
    echo -e "${YELLOW}⚠️  Xcode project not found. Generating from project.yml...${NC}"
    
    if ! command -v xcodegen &> /dev/null; then
        echo -e "${RED}❌ xcodegen is not installed.${NC}"
        echo "Install it with: brew install xcodegen"
        echo "Or create the project manually in Xcode."
        exit 1
    fi
    
    echo "Generating Xcode project..."
    xcodegen generate
    
    if [ ! -f "${PROJECT_NAME}.xcodeproj/project.pbxproj" ]; then
        echo -e "${RED}❌ Failed to generate Xcode project.${NC}"
        exit 1
    fi
    
    echo -e "${GREEN}✅ Xcode project generated.${NC}"
    echo ""
fi

# Create build directory
mkdir -p build
mkdir -p "${EXPORT_PATH}"

# Check if config/export/ExportOptions.plist exists, create if not
if [ ! -f "${EXPORT_OPTIONS_PLIST}" ]; then
    mkdir -p "$(dirname "${EXPORT_OPTIONS_PLIST}")"
    echo -e "${YELLOW}⚠️  config/export/ExportOptions.plist not found. Creating default...${NC}"
    cat > "${EXPORT_OPTIONS_PLIST}" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>app-store</string>
    <key>teamID</key>
    <string>${TEAM_ID}</string>
    <key>uploadBitcode</key>
    <false/>
    <key>uploadSymbols</key>
    <true/>
    <key>compileBitcode</key>
    <false/>
    <key>signingStyle</key>
    <string>automatic</string>
</dict>
</plist>
EOF
    echo -e "${GREEN}✅ Created ${EXPORT_OPTIONS_PLIST}${NC}"
    echo ""
fi

# Step 1: Clean previous builds
echo "🧹 Cleaning previous builds..."
xcodebuild clean \
    -project "${PROJECT_NAME}.xcodeproj" \
    -scheme "${SCHEME}" \
    -configuration Release \
    > /dev/null 2>&1 || true
echo -e "${GREEN}✅ Clean complete${NC}"
echo ""

# Step 2: Archive
echo "📦 Archiving app..."
echo "   (This may take a few minutes...)"
echo ""

xcodebuild archive \
    -project "${PROJECT_NAME}.xcodeproj" \
    -scheme "${SCHEME}" \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath "${ARCHIVE_PATH}" \
    CODE_SIGN_STYLE=Automatic \
    DEVELOPMENT_TEAM="${TEAM_ID}" \
    PROVISIONING_PROFILE_SPECIFIER="" \
    | xcpretty || {
        echo -e "${RED}❌ Archive failed.${NC}"
        echo ""
        echo "Common issues:"
        echo "1. Check that your Apple Developer account is signed in to Xcode"
        echo "2. Verify Team ID is correct: ${TEAM_ID}"
        echo "3. Ensure Bundle ID matches: ${BUNDLE_ID}"
        echo "4. Check that 'Automatically manage signing' is enabled in Xcode"
        exit 1
    }

if [ ! -d "${ARCHIVE_PATH}" ]; then
    echo -e "${RED}❌ Archive was not created.${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Archive created: ${ARCHIVE_PATH}${NC}"
echo ""

# Step 3: Export
echo "📤 Exporting archive for App Store..."
echo ""

xcodebuild -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_PATH}" \
    -exportOptionsPlist "${EXPORT_OPTIONS_PLIST}" \
    | xcpretty || {
        echo -e "${RED}❌ Export failed.${NC}"
        echo ""
        echo "This might be due to:"
        echo "1. Missing or invalid provisioning profile"
        echo "2. Code signing issues"
        echo "3. Invalid config/export/ExportOptions.plist"
        echo ""
        echo "Try using Xcode GUI instead:"
        echo "1. Open ${PROJECT_NAME}.xcodeproj"
        echo "2. Product > Archive"
        echo "3. Distribute App > App Store Connect > Upload"
        exit 1
    }

IPA_PATH="${EXPORT_PATH}/${PROJECT_NAME}.ipa"
if [ ! -f "${IPA_PATH}" ]; then
    echo -e "${RED}❌ IPA file was not created.${NC}"
    exit 1
fi

echo -e "${GREEN}✅ IPA exported: ${IPA_PATH}${NC}"
echo ""

# Step 4: Upload to App Store Connect
echo "☁️  Uploading to App Store Connect..."
echo "   (This may take 5-15 minutes...)"
echo ""

# Check if xcrun altool is available (Xcode 13+)
if command -v xcrun &> /dev/null && xcrun altool --help &> /dev/null; then
    echo "Using xcrun altool for upload..."
    echo ""
    echo -e "${YELLOW}⚠️  You'll need to authenticate with App Store Connect.${NC}"
    echo ""
    echo "Option 1: Use App Store Connect API Key (Recommended)"
    echo "  Set these environment variables:"
    echo "    export APP_STORE_CONNECT_API_KEY='path/to/AuthKey_XXXXXXXX.p8'"
    echo "    export APP_STORE_CONNECT_API_ISSUER='your-issuer-id'"
    echo ""
    echo "Option 2: Use Apple ID credentials (will prompt)"
    echo ""
    read -p "Press Enter to continue with upload (or Ctrl+C to cancel)..."
    
    if [ -n "${APP_STORE_CONNECT_API_KEY}" ] && [ -n "${APP_STORE_CONNECT_API_ISSUER}" ]; then
        # Use API key
        xcrun altool --upload-app \
            --type ios \
            --file "${IPA_PATH}" \
            --apiKey "${APP_STORE_CONNECT_API_KEY}" \
            --apiIssuer "${APP_STORE_CONNECT_API_ISSUER}" \
            --verbose || {
                echo -e "${RED}❌ Upload failed.${NC}"
                echo ""
                echo "You can also upload manually:"
                echo "1. Open Xcode"
                echo "2. Window > Organizer"
                echo "3. Select the archive"
                echo "4. Distribute App > App Store Connect > Upload"
                exit 1
            }
    else
        # Use Apple ID (will prompt)
        xcrun altool --upload-app \
            --type ios \
            --file "${IPA_PATH}" \
            --username "${APP_STORE_CONNECT_USERNAME:-}" \
            --password "${APP_STORE_CONNECT_PASSWORD:-}" \
            --verbose || {
                echo -e "${RED}❌ Upload failed.${NC}"
                echo ""
                echo "You can also upload manually:"
                echo "1. Open Xcode"
                echo "2. Window > Organizer"
                echo "3. Select the archive"
                echo "4. Distribute App > App Store Connect > Upload"
                exit 1
            }
    fi
else
    echo -e "${YELLOW}⚠️  xcrun altool not available.${NC}"
    echo ""
    echo "Please upload manually using Xcode:"
    echo "1. Open Xcode"
    echo "2. Window > Organizer (or Product > Archive)"
    echo "3. Select the archive: ${ARCHIVE_PATH}"
    echo "4. Click 'Distribute App'"
    echo "5. Select 'App Store Connect'"
    echo "6. Select 'Upload'"
    echo "7. Follow the prompts"
    echo ""
    echo "Or use the IPA file directly:"
    echo "   ${IPA_PATH}"
    exit 0
fi

echo ""
echo -e "${GREEN}✅ Upload complete!${NC}"
echo ""
echo "Next steps:"
echo "1. Go to App Store Connect: https://appstoreconnect.apple.com"
echo "2. Navigate to My Apps > ${PROJECT_NAME} > TestFlight"
echo "3. Wait for processing (10-30 minutes)"
echo "4. Add testers and distribute the build"
echo ""
echo "Archive location: ${ARCHIVE_PATH}"
echo "IPA location: ${IPA_PATH}"








