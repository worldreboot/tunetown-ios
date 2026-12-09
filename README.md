# TuneTown iOS Native Clone

This directory contains the Swift source code for a native iOS version of the TuneTown app, replicating the functionality of the React Native application.

The rhythm game uses a native portrait Metal renderer with bundled assets and settings. Gameplay renders directly through `MTKView`; it does not embed a WebView. See [the integration and build notes](docs/integrations/PORTRAIT_RHYTHM.md) for native resources, verification, and remaining device checks.

## Quick Setup

**On Windows (no Mac):** Codemagic builds and uploads to TestFlight on every push to `main`, and logs and crashes are readable from Windows. See [docs/release-build/CODEMAGIC_SETUP.md](docs/release-build/CODEMAGIC_SETUP.md).

### Option 1: Automated Setup (Recommended)

If you have `xcodegen` installed:
```bash
scripts/ios/setup_xcode.sh
```

To install xcodegen:
```bash
brew install xcodegen
```

### Option 2: Manual Setup

Follow the detailed instructions in [docs/release-build/XCODE_SETUP.md](docs/release-build/XCODE_SETUP.md) for step-by-step manual setup in Xcode.

## Quick Summary

Since this project was generated in an environment without Xcode, it provides the source files but not the `.xcodeproj` project file (which is complex binary/XML).

**What you need:**
1. Create an Xcode project (automated with xcodegen, or manually)
2. Import all Swift files from the `TuneTown` folder
3. Add Supabase package dependency
4. Configure Info.plist with necessary permissions

## Structure

- `TuneTown/`: Native iOS app source.
- `OneSignalNotificationServiceExtension/`: Push notification extension.
- `attestation-server/`: App Attestation backend service.
- `assets/`: Shared assets and reference material.
- `config/export/`: App Store export option plists.
- `docs/`: Setup, release, integration, security, and migration notes.
- `scripts/`: iOS release/device helpers and backend diagnostics.
- `tune64/`: Separate nested repo for the React Native/Expo app and Supabase functions.

## Dependencies

- **Supabase Swift SDK**: Added via Swift Package Manager
- **System Frameworks**: SwiftUI, PhotosUI, AuthenticationServices

## Setup Instructions

### First Time Setup (On Your Mac)

1. **Clone this repository** on your Mac (see [docs/migration-parity/CLONE_INSTRUCTIONS.md](docs/migration-parity/CLONE_INSTRUCTIONS.md))
2. **Set up Xcode project** (see [docs/release-build/XCODE_SETUP.md](docs/release-build/XCODE_SETUP.md) or use `scripts/ios/setup_xcode.sh`)
3. **Build and run** in Xcode

### Push to Remote Repository First

Before cloning on your Mac, you need to push this repository to GitHub/GitLab. See [docs/migration-parity/CLONE_INSTRUCTIONS.md](docs/migration-parity/CLONE_INSTRUCTIONS.md) for step-by-step instructions.

For detailed setup instructions, see:
- [docs/migration-parity/CLONE_INSTRUCTIONS.md](docs/migration-parity/CLONE_INSTRUCTIONS.md) - How to push and clone this repository
- [docs/release-build/QUICK_START.md](docs/release-build/QUICK_START.md) - Quick setup guide after cloning
- [docs/release-build/XCODE_SETUP.md](docs/release-build/XCODE_SETUP.md) - Detailed Xcode project setup guide
- [docs/release-build/GIT_SETUP.md](docs/release-build/GIT_SETUP.md) - Git repository workflow and best practices
