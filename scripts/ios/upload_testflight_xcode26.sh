#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROJECT="${ASC_PROJECT:-TuneTown}"
SCHEME="${ASC_SCHEME:-TuneTown}"
TEAM_ID="${TEAM_ID:-5X83WQBKD2}"
XCODEBUILD="${XCODEBUILD:-/Applications/Xcode-26.app/Contents/Developer/usr/bin/xcodebuild}"
ARCHIVE_PATH="${ARCHIVE_PATH:-./build/${PROJECT}.xcarchive}"
EXPORT_PATH="${EXPORT_PATH:-./build/export-testflight-xcode26}"
EXPORT_OPTIONS="${EXPORT_OPTIONS:-./config/export/ExportOptionsUpload.plist}"

ASC_ENV="${ASC_ENV:-./.asc.env}"
SIGNING_CERT="${SIGNING_CERT:-./signing/distribution.cer}"
SIGNING_KEY="${SIGNING_KEY:-./signing/AppleDistribution.key}"
BUILD_KEYCHAIN="${BUILD_KEYCHAIN:-/tmp/tunetown-build.keychain-db}"
BUILD_KEYCHAIN_PASSWORD="${BUILD_KEYCHAIN_PASSWORD:-tunetown}"
P12_PATH="${P12_PATH:-/tmp/TuneTownDistribution.p12}"
P12_PASSWORD="${P12_PASSWORD:-tunetown}"

require_file() {
  if [ ! -f "$1" ]; then
    echo "Missing required file: $1" >&2
    exit 1
  fi
}

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing required command: $1" >&2
    exit 1
  fi
}

require_file "$ASC_ENV"
require_file "$SIGNING_CERT"
require_file "$SIGNING_KEY"
require_file "$EXPORT_OPTIONS"
require_file "${PROJECT}.xcodeproj/project.pbxproj"
require_file "$XCODEBUILD"
require_command openssl
require_command security

set -a
# shellcheck disable=SC1090
source "$ASC_ENV"
set +a

: "${ASC_KEY_ID:?ASC_KEY_ID must be set in $ASC_ENV}"
: "${ASC_ISSUER_ID:?ASC_ISSUER_ID must be set in $ASC_ENV}"
: "${ASC_KEY_PATH:?ASC_KEY_PATH must be set in $ASC_ENV}"

ASC_KEY_ABS="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)/$(basename "$ASC_KEY_PATH")"
require_file "$ASC_KEY_ABS"

echo "Preparing temporary signing keychain..."
security create-keychain -p "$BUILD_KEYCHAIN_PASSWORD" "$BUILD_KEYCHAIN" 2>/dev/null || true
security unlock-keychain -p "$BUILD_KEYCHAIN_PASSWORD" "$BUILD_KEYCHAIN"
security set-keychain-settings -lut 21600 "$BUILD_KEYCHAIN"

openssl pkcs12 -legacy -export \
  -inkey "$SIGNING_KEY" \
  -in "$SIGNING_CERT" \
  -out "$P12_PATH" \
  -passout "pass:${P12_PASSWORD}"

security import "$P12_PATH" \
  -k "$BUILD_KEYCHAIN" \
  -P "$P12_PASSWORD" \
  -T /usr/bin/codesign \
  -T /usr/bin/security \
  -T "$XCODEBUILD"

security set-key-partition-list \
  -S apple-tool:,apple:,codesign: \
  -s \
  -k "$BUILD_KEYCHAIN_PASSWORD" \
  "$BUILD_KEYCHAIN" >/dev/null

security list-keychains -d user -s "$BUILD_KEYCHAIN" "$HOME/Library/Keychains/login.keychain-db"

echo "Available signing identities:"
security find-identity -v -p codesigning "$BUILD_KEYCHAIN"

echo "Archiving ${PROJECT} with Xcode 26..."
"$XCODEBUILD" archive \
  -project "${PROJECT}.xcodeproj" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_STYLE=Manual \
  OTHER_CODE_SIGN_FLAGS="--keychain $BUILD_KEYCHAIN"

echo "Exporting and uploading archive to App Store Connect..."
"$XCODEBUILD" -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_PATH" \
  -exportOptionsPlist "$EXPORT_OPTIONS" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$ASC_KEY_ABS" \
  -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID" \
  OTHER_CODE_SIGN_FLAGS="--keychain $BUILD_KEYCHAIN"

echo "Upload finished. App Store Connect will continue processing the build."
