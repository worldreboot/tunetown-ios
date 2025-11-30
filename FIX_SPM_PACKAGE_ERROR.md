# Fix: "Missing package product 'AppsFlyerLib'" Error

## 🔍 Why This Error Occurs

The error "Missing package product 'AppsFlyerLib'" happens because:
- ✅ The package dependency is correctly added to `project.yml`
- ✅ The project file has been regenerated
- ❌ **Xcode hasn't resolved/downloaded the packages yet**

XcodeGen adds the dependency reference, but Xcode itself needs to fetch the packages from GitHub.

---

## ✅ Solution: Resolve Packages in Xcode

### Step 1: Open Xcode Project

```bash
open TuneTown.xcodeproj
```

### Step 2: Resolve Package Dependencies

**Option A: Automatic (Recommended)**
- Xcode should automatically prompt you to resolve packages
- Click **"Resolve Package Versions"** when prompted
- Or wait - Xcode often resolves packages automatically when you open the project

**Option B: Manual**
1. In Xcode, go to **File → Packages → Resolve Package Versions**
2. Wait for packages to download (you'll see progress indicator)
3. Xcode will download:
   - Supabase
   - Superwall
   - **AppsFlyerFramework** (the one causing the error)

### Step 3: Verify Packages Are Resolved

1. In Project Navigator (left sidebar), expand **"Package Dependencies"**
2. You should see:
   - ✅ supabase-swift
   - ✅ Superwall-iOS  
   - ✅ AppsFlyerFramework

3. If AppsFlyerFramework is missing or shows an error:
   - Right-click on it → **"Reset Package Caches"**
   - Or: **File → Packages → Reset Package Caches**
   - Then: **File → Packages → Resolve Package Versions** again

### Step 4: Build

- Product → Build (⌘B)
- Error should be resolved!

---

## 🔍 Alternative: Check Product Name

If resolving packages doesn't work, the product name might be incorrect. Let me verify:

1. In Xcode, select the project in Navigator
2. Select the **TuneTown** target
3. Go to **"Package Dependencies"** tab
4. Find **AppsFlyerFramework** in the list
5. Expand it to see available products
6. Check if the product is named:
   - `AppsFlyerLib` ✅ (what we're using)
   - `AppsFlyerFramework` (alternative name)
   - Something else

If it's different, I'll need to update `project.yml`.

---

## 📋 Quick Fix Steps

**In Xcode**:
1. File → Packages → **Resolve Package Versions**
2. Wait for download to complete
3. Build (⌘B)

**If still not working**:
1. File → Packages → **Reset Package Caches**
2. File → Packages → **Resolve Package Versions**
3. Clean Build Folder (⇧⌘K)
4. Build (⌘B)

---

## ✅ Expected Result

After resolving packages:
- ✅ "Package Dependencies" shows AppsFlyerFramework
- ✅ No "Missing package product" error
- ✅ Build succeeds
- ✅ `import AppsFlyerLib` works

