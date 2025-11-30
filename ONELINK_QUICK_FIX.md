# OneLink Template Quick Fix

## 🎯 Action Required

Your invite links are generating raw `app.appsflyer.com` URLs instead of proper OneLink format. Here's how to fix it:

---

## ✅ Step 1: Get Your Template ID

1. Go to **AppsFlyer Dashboard**
2. Navigate to **Engagement > OneLink Management**
3. Find your template (or create one)
4. **Copy the Template ID** (e.g., `A1b2`, `ref1`, etc.)

---

## ✅ Step 2: Set Template ID in Info.plist

**File**: `TuneTown/Info.plist`

Replace `YOUR_TEMPLATE_ID_HERE` with your actual template ID:

```xml
<key>AppsFlyerOneLinkID</key>
<string>YOUR_ACTUAL_TEMPLATE_ID</string>
```

**Example:**
```xml
<key>AppsFlyerOneLinkID</key>
<string>A1b2</string>
```

---

## ✅ Step 3: Also Set in Code (Optional but Recommended)

**File**: `TuneTown/Services/AppsFlyerService.swift`

Find this line (around line 16):

```swift
private let oneLinkTemplateID: String? = nil // e.g., "A1b2" or "ref1"
```

Replace with your actual template ID:

```swift
private let oneLinkTemplateID: String? = "YOUR_ACTUAL_TEMPLATE_ID" // e.g., "A1b2"
```

---

## 🔍 Step 4: Verify Link Format

After setting the template ID:

1. **Generate an invite link** in your app
2. **Check console output** - should see:
   ```
   ✅ Generated OneLink invite: https://tune64.onelink.me/TEMPLATE_ID/...
   ```
3. **Should NOT see**:
   ```
   ❌ https://app.appsflyer.com/...
   ```

---

## 📋 Verification Checklist

- [ ] Template ID copied from AppsFlyer Dashboard
- [ ] `AppsFlyerOneLinkID` set in `Info.plist`
- [ ] `oneLinkTemplateID` set in `AppsFlyerService.swift`
- [ ] Test link generation - verify format
- [ ] Links should use `tune64.onelink.me/TEMPLATE_ID` format

---

## 🆘 If Links Still Use Raw URLs

1. **Verify template is active** in AppsFlyer Dashboard
2. **Check template has iOS redirect** configured
3. **Ensure template ID matches exactly** (case-sensitive)
4. **Rebuild app** after changing Info.plist
5. **Check console logs** for specific error messages

---

## ✅ What Changed

The code now:
- ✅ Checks for OneLink template ID configuration
- ✅ Provides helpful error messages if not configured
- ✅ Verifies generated links are in correct format
- ✅ Falls back gracefully if template not found

**All you need to do**: Set your Template ID in the two places above!

