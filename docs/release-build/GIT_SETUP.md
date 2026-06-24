# Git Repository Setup Guide

This guide will help you set up this iOS project as a separate git repository that you can clone on your Mac.

## Initial Setup (First Time)

### On Windows/Current Machine

The repository has already been initialized in this directory. To prepare it for pushing to a remote:

1. **Review the files that will be committed:**
   ```bash
   cd separate-ios
   git status
   ```

2. **Add all files:**
   ```bash
   git add .
   ```

3. **Make initial commit:**
   ```bash
   git commit -m "Initial commit: TuneTown iOS native app"
   ```

### Create Remote Repository

Choose one of these options:

#### Option A: GitHub (Recommended)

1. Go to [GitHub.com](https://github.com) and sign in
2. Click **New repository** (or go to https://github.com/new)
3. Repository name: `tunetown-ios` (or your preferred name)
4. Description: "Native iOS version of TuneTown app"
5. Choose **Private** or **Public**
6. **DO NOT** initialize with README, .gitignore, or license (we already have these)
7. Click **Create repository**

#### Option B: GitLab

1. Go to [GitLab.com](https://gitlab.com) and sign in
2. Click **New project** > **Create blank project**
3. Project name: `tunetown-ios`
4. Visibility: Choose your preference
5. **DO NOT** initialize with README (we already have it)
6. Click **Create project**

#### Option C: Bitbucket

1. Go to [Bitbucket.org](https://bitbucket.org) and sign in
2. Click **Create** > **Repository**
3. Repository name: `tunetown-ios`
4. Access level: Choose your preference
5. **DO NOT** include README
6. Click **Create repository**

### Push to Remote

After creating the remote repository, add it as origin and push:

```bash
# Replace <your-username> and <repo-name> with your actual values
git remote add origin https://github.com/<your-username>/<repo-name>.git

# Or if using SSH:
# git remote add origin git@github.com:<your-username>/<repo-name>.git

git branch -M main
git push -u origin main
```

## Cloning on Mac

Once the repository is pushed to the remote, you can clone it on your Mac:

```bash
# Navigate to where you want the project
cd ~/Desktop
# or
cd ~/Documents/Projects

# Clone the repository
git clone https://github.com/<your-username>/<repo-name>.git
cd <repo-name>

# Now set up the Xcode project (see XCODE_SETUP.md or README.md)
chmod +x setup_xcode.sh
scripts/ios/setup_xcode.sh
```

## What's Included in the Repository

The repository includes:
- ✅ All Swift source files (`TuneTown/` directory)
- ✅ `project.yml` for XcodeGen
- ✅ `Info.plist` configuration
- ✅ Setup scripts and documentation
- ✅ `.gitignore` for Xcode projects

**Excluded:**
- ❌ Generated Xcode project files (`.xcodeproj/`, `.xcworkspace/`)
- ❌ User-specific settings (`xcuserdata/`)
- ❌ Build artifacts and derived data
- ❌ Swift Package Manager dependencies (resolved on clone)

## Workflow Recommendations

### Branch Strategy
```bash
# Create feature branches
git checkout -b feature/new-screen
git checkout -b bugfix/fix-crash

# Push branches
git push -u origin feature/new-screen
```

### Making Changes

1. **Before making changes:**
   ```bash
   git pull origin main
   ```

2. **After making changes:**
   ```bash
   git add .
   git commit -m "Description of changes"
   git push
   ```

### Keeping .xcodeproj Out of Git

The `.gitignore` is configured to exclude generated Xcode project files. This means:
- Each developer regenerates the project using `xcodegen generate`
- The `project.yml` file is the source of truth
- No merge conflicts from Xcode project file changes

**Important:** Always commit changes to `project.yml` if you modify project settings, and team members should regenerate their projects.

## Troubleshooting

### If you accidentally committed .xcodeproj

Remove it from git history (but keep locally):
```bash
git rm -r --cached TuneTown.xcodeproj/
git commit -m "Remove Xcode project from git"
```

### If xcodegen is not installed on Mac

```bash
# Install Homebrew if needed
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Install xcodegen
brew install xcodegen
```

### If you need to update the remote URL

```bash
git remote set-url origin <new-url>
```

## Useful Git Commands

```bash
# Check status
git status

# View commit history
git log --oneline

# Create and switch to new branch
git checkout -b branch-name

# Push new branch
git push -u origin branch-name

# Pull latest changes
git pull origin main

# View remote URL
git remote -v
```

