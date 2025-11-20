# TuneTown iOS Native Clone

This directory contains the Swift source code for a native iOS version of the TuneTown app, replicating the functionality of the React Native application.

## 🚀 Quick Setup

### Option 1: Automated Setup (Recommended)

If you have `xcodegen` installed:
```bash
cd separate-ios
chmod +x setup_xcode.sh
./setup_xcode.sh
```

To install xcodegen:
```bash
brew install xcodegen
```

### Option 2: Manual Setup

Follow the detailed instructions in **[XCODE_SETUP.md](./XCODE_SETUP.md)** for step-by-step manual setup in Xcode.

## 📋 Quick Summary

Since this project was generated in an environment without Xcode, it provides the source files but not the `.xcodeproj` project file (which is complex binary/XML).

**What you need:**
1. Create an Xcode project (automated with xcodegen, or manually)
2. Import all Swift files from the `TuneTown` folder
3. Add Supabase package dependency
4. Configure Info.plist with necessary permissions

## 📁 Structure

- **App**: Contains the entry point and main content view.
- **Views**: Contains the screens for each tab (Home, Library, Trade, Inbox, Profile).
- **Models**: Data models matching the Supabase types.
- **Services**: API and data services.
- **ViewModels**: Business logic and state management.

## 📦 Dependencies

- **Supabase Swift SDK**: Added via Swift Package Manager
- **System Frameworks**: SwiftUI, PhotosUI, AuthenticationServices

## 🔧 Setup Instructions

### First Time Setup (On Your Mac)

1. **Clone this repository** on your Mac (see [CLONE_INSTRUCTIONS.md](./CLONE_INSTRUCTIONS.md))
2. **Set up Xcode project** (see [XCODE_SETUP.md](./XCODE_SETUP.md) or use the automated script)
3. **Build and run** in Xcode

### Push to Remote Repository First

Before cloning on your Mac, you need to push this repository to GitHub/GitLab. See **[CLONE_INSTRUCTIONS.md](./CLONE_INSTRUCTIONS.md)** for step-by-step instructions.

For detailed setup instructions, see:
- **[CLONE_INSTRUCTIONS.md](./CLONE_INSTRUCTIONS.md)** - How to push and clone this repository
- **[QUICK_START.md](./QUICK_START.md)** - Quick setup guide (after cloning)
- **[XCODE_SETUP.md](./XCODE_SETUP.md)** - Detailed Xcode project setup guide
- **[GIT_SETUP.md](./GIT_SETUP.md)** - Git repository workflow and best practices
