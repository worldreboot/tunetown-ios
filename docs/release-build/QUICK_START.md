# Quick Start Guide

Get your TuneTown iOS project up and running on your Mac in minutes!

## Prerequisites

- macOS with Xcode installed (latest version recommended)
- Git installed (usually comes with Xcode)
- [xcodegen](https://github.com/yonaskolb/XcodeGen) (optional but recommended)

## Step 1: Install xcodegen (Recommended)

```bash
brew install xcodegen
```

If you don't have Homebrew:
```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

## Step 2: Clone the Repository

### On Your Mac:

```bash
# Navigate to where you want the project
cd ~/Desktop
# or
cd ~/Documents/Projects

# Clone the repository (replace with your actual repository URL)
git clone <your-repo-url> tunetown-ios
cd tunetown-ios
```

### If you haven't set up the remote repository yet:

See **[GIT_SETUP.md](./GIT_SETUP.md)** for instructions on creating and pushing to a remote repository.

## Step 3: Generate Xcode Project

### Option A: Using the Setup Script (Recommended)

```bash
chmod +x setup_xcode.sh
scripts/ios/setup_xcode.sh
```

This will:
- Check if xcodegen is installed
- Generate the Xcode project
- Open it automatically in Xcode

### Option B: Manual xcodegen

```bash
xcodegen generate
open TuneTown.xcodeproj
```

### Option C: Manual Xcode Setup

Follow the detailed instructions in **[XCODE_SETUP.md](./XCODE_SETUP.md)**.

## Step 4: Wait for Package Resolution

After opening in Xcode:

1. Wait for Xcode to resolve the Supabase package dependency (you'll see a progress indicator)
2. This usually takes 30-60 seconds

## Step 5: Build and Run

1. Select a simulator from the device selector (e.g., "iPhone 15 Pro")
2. Press **Cmd + R** to build and run
3. Wait for the app to launch in the simulator

## Troubleshooting

### xcodegen not found
```bash
brew install xcodegen
```

### Package resolution fails
1. Go to **File > Packages > Reset Package Caches**
2. Then **File > Packages > Resolve Package Versions**

### Build errors
1. Clean build folder: **Product > Clean Build Folder** (Cmd + Shift + K)
2. Build again: **Product > Build** (Cmd + B)

### Supabase import errors
- Ensure package was resolved (check Package Dependencies in Project Navigator)
- Make sure you're on iOS 17.0+ deployment target

## Next Steps

- Configure Supabase credentials in `TuneTown/App/SupabaseManager.swift` if needed
- Set up code signing for device testing
- Start developing!

## Need Help?

- **[XCODE_SETUP.md](./XCODE_SETUP.md)** - Detailed Xcode setup instructions
- **[GIT_SETUP.md](./GIT_SETUP.md)** - Git repository workflow
- **[README.md](../../README.md)** - Project overview
