# How to Clone and Set Up on Mac

This is a standalone git repository for the TuneTown iOS project. Follow these steps to get it running on your Mac.

## Prerequisites

- macOS with Xcode installed
- Git installed (comes with Xcode)
- Optional: [xcodegen](https://github.com/yonaskolb/XcodeGen) for automated setup

## Step 1: Push to Remote Repository

First, you need to push this repository to a remote hosting service (GitHub, GitLab, etc.).

### Create Remote Repository

Choose one:

#### GitHub
1. Go to https://github.com/new
2. Repository name: `tunetown-ios`
3. Set as Private (recommended) or Public
4. **DO NOT** initialize with README, .gitignore, or license
5. Click "Create repository"

#### GitLab
1. Go to https://gitlab.com/projects/new
2. Project name: `tunetown-ios`
3. Visibility: Choose your preference
4. **DO NOT** initialize with README
5. Click "Create project"

### Push from Windows Machine

On your Windows machine (in the `separate-ios` directory):

```powershell
# Add remote (replace with your actual repository URL)
git remote add origin https://github.com/<your-username>/tunetown-ios.git

# Rename branch to main (if needed)
git branch -M main

# Push to remote
git push -u origin main
```

If using SSH:
```powershell
git remote add origin git@github.com:<your-username>/tunetown-ios.git
git branch -M main
git push -u origin main
```

## Step 2: Clone on Mac

Now on your Mac:

```bash
# Navigate to where you want the project
cd ~/Desktop
# or
cd ~/Documents/Projects

# Clone the repository (replace with your actual URL)
git clone https://github.com/<your-username>/tunetown-ios.git
cd tunetown-ios
```

Or using SSH:
```bash
git clone git@github.com:<your-username>/tunetown-ios.git
cd tunetown-ios
```

## Step 3: Set Up Xcode Project

### Quick Setup (Recommended)

If you have xcodegen installed:

```bash
# Install xcodegen if needed
brew install xcodegen

# Run setup script
chmod +x setup_xcode.sh
scripts/ios/setup_xcode.sh
```

### Manual Setup

If you don't have xcodegen, follow the manual instructions in **[XCODE_SETUP.md](../release-build/XCODE_SETUP.md)**.

## Step 4: Build and Run

1. **Wait for package resolution** - Xcode will automatically download the Supabase package
2. **Select a simulator** - Choose an iPhone simulator from the device selector
3. **Build and run** - Press `Cmd + R` or click the Run button

## Verification

You should see:
- ✅ Xcode project opens (`TuneTown.xcodeproj`)
- ✅ Supabase package appears in Package Dependencies
- ✅ Project builds without errors
- ✅ App launches in simulator

## Troubleshooting

### xcodegen not found
```bash
# Install Homebrew if needed
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Install xcodegen
brew install xcodegen
```

### Package resolution fails
1. In Xcode: **File > Packages > Reset Package Caches**
2. Then: **File > Packages > Resolve Package Versions**

### Build errors
1. Clean build: **Product > Clean Build Folder** (`Cmd + Shift + K`)
2. Build again: **Product > Build** (`Cmd + B`)

## Repository Structure

```
tunetown-ios/
├── TuneTown/              # All Swift source files
│   ├── App/              # Entry point
│   ├── Views/            # UI screens
│   ├── Models/           # Data models
│   ├── Services/         # API services
│   └── ViewModels/       # Business logic
├── project.yml           # XcodeGen configuration
├── setup_xcode.sh        # Automated setup script
├── Info.plist            # App configuration
├── .gitignore            # Git ignore rules
└── README.md             # Project overview
```

## What's Excluded from Git

The `.gitignore` excludes:
- Generated Xcode project files (`.xcodeproj/`)
- User-specific settings (`xcuserdata/`)
- Build artifacts
- Derived data

This means each developer generates the project using `xcodegen generate` based on `project.yml`.

## Next Steps

- Configure Supabase credentials if needed
- Set up code signing for device testing
- Start developing features!

For more details, see:
- **[QUICK_START.md](../release-build/QUICK_START.md)** - Quick start guide
- **[XCODE_SETUP.md](../release-build/XCODE_SETUP.md)** - Detailed Xcode setup
- **[GIT_SETUP.md](../release-build/GIT_SETUP.md)** - Git workflow guide
