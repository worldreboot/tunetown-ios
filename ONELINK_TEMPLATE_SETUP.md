# OneLink Template Setup Guide

## 🔍 Problem Identified

If your invite links look like `https://app.appsflyer.com/id123456789...`, you're using **raw** attribution links instead of **OneLink** templates. This causes:

1. **Universal Links won't work** - Links won't open the app directly if installed
2. **Looks unprofessional** - Generic `app.appsflyer.com` links look spammy
3. **Poor user experience** - Users go through Safari instead of direct app open

---

## ✅ Solution: Configure OneLink Template

### Step 1: Get Your OneLink Template ID

1. **Go to AppsFlyer Dashboard**
2. **Navigate to**: Engagement > OneLink Management
3. **Find your template** (or create one if it doesn't exist)
4. **Copy the Template ID** (usually a short code like `A1b2`, `ref1`, or similar)

**Note**: The Template ID is **different** from your subdomain. Your subdomain is `tune64.onelink.me` (already configured in entitlements), but the Template ID is the specific template identifier.

---

### Step 2: Configure in Code

**File**: `TuneTown/Services/AppsFlyerService.swift`

Update the `oneLinkTemplateID` property:

```swift
// OneLink Configuration
// Get this from AppsFlyer Dashboard > Engagement > OneLink Management
private let oneLinkTemplateID: String? = "YOUR_TEMPLATE_ID_HERE" // e.g., "A1b2" or "ref1"
```

**Replace `YOUR_TEMPLATE_ID_HERE` with your actual template ID.**

---

### Step 3: (Optional) Add to Info.plist

**File**: `TuneTown/Info.plist`

The `AppsFlyerOneLinkID` key has been added. You can optionally set it here as a backup:

```xml
<key>AppsFlyerOneLinkID</key>
<string>YOUR_TEMPLATE_ID_HERE</string>
```

**However, setting it in code (Step 2) is preferred** as it's more explicit and easier to update.

---

## 🎯 What This Fixes

### Before (Raw AppsFlyer URL):
```
https://app.appsflyer.com/id123456789?pid=invite&c=referral_2025&af_dp=tune64%3A%2F%2F...
```

### After (OneLink Format):
```
https://tune64.onelink.me/A1b2?deep_link_value=USER_ID&af_sub1=USER_ID&referrer_id=USER_ID
```

### Benefits:
- ✅ **Universal Links work** - App opens directly if installed
- ✅ **Professional appearance** - Uses your branded subdomain
- ✅ **Better tracking** - OneLink provides better analytics
- ✅ **iMessage previews** - Rich previews in Messages app

---

## 🔍 Verification

After setting the template ID, test link generation:

1. **Generate an invite link** in your app
2. **Check the console output**:
   - ✅ Should see: `Generated OneLink invite: https://tune64.onelink.me/TEMPLATE_ID/...`
   - ❌ Should NOT see: `https://app.appsflyer.com/...`

3. **Test Universal Links**:
   - Send link to a device with app installed
   - Tap the link
   - **Should open app directly** (not Safari first)

---

## 📋 Checklist

- [ ] OneLink template created in AppsFlyer Dashboard
- [ ] Template ID copied (short code like `A1b2`)
- [ ] `oneLinkTemplateID` set in `AppsFlyerService.swift`
- [ ] Template configured with iOS redirects in Dashboard
- [ ] Test link generation - verify format
- [ ] Test Universal Links - verify direct app open

---

## 🆘 Troubleshooting

### Link Still Shows `app.appsflyer.com`

**Possible Causes:**
1. Template ID is incorrect or doesn't exist
2. Template is inactive in AppsFlyer Dashboard
3. Template doesn't have iOS redirect configured
4. SDK version issue - try updating AppsFlyer framework

**Solution:**
1. Double-check Template ID in Dashboard
2. Verify template is active
3. Ensure iOS redirect is set up in template settings
4. Check console logs for specific error messages

### Universal Links Not Working

**Check:**
1. Associated domains configured correctly (`tune64.onelink.me` in entitlements) ✅ Already done
2. Apple App Site Association file served by AppsFlyer (usually automatic)
3. Link format matches OneLink template exactly
4. Testing on real device (not simulator)

---

## 📚 Additional Resources

- [AppsFlyer OneLink Documentation](https://dev.appsflyer.com/hc/docs/onelink-overview)
- [OneLink Template Setup Guide](https://dev.appsflyer.com/hc/docs/onelink-template-setup)
- [Universal Links Setup](https://dev.appsflyer.com/hc/docs/universal-links)

---

## ✅ Code Changes Applied

The following improvements have been made:

1. ✅ Added `oneLinkTemplateID` property to `AppsFlyerService`
2. ✅ Added explicit `setOneLinkID()` call in `generateInviteLinkWithHelper()`
3. ✅ Added verification logic to detect raw AppsFlyer URLs
4. ✅ Updated `generateOneLinkInvite()` to use correct subdomain
5. ✅ Added `AppsFlyerOneLinkID` key to Info.plist (optional backup)

**Next Step**: Set your actual Template ID in `AppsFlyerService.swift`!

