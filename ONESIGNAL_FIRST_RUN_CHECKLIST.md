# OneSignal First Run Checklist

## ✅ What Should Happen When You Build & Run

### On App Launch

1. **OneSignal Initializes** (immediately on launch)
   - Look for in Xcode console: `✅ [PushNotificationService] OneSignal initialized with App ID: e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a`
   - This happens automatically in `AppDelegate.didFinishLaunchingWithOptions`

### After User Signs In

2. **Device Gets Linked to User** (after authentication)
   - Look for: `🔔 [PushNotificationService] Linked device to User ID: [your-uuid]`
   - This happens in `ContentView.checkSession()` after successful authentication

3. **Notification Permission Prompt Appears**
   - The system permission dialog will appear asking: "Tune64 Would Like to Send You Notifications"
   - This is triggered by `OneSignal.Notifications.requestPermission()` in `loginUser()`

4. **User Accepts/Denies Permission**
   - If accepted: `🔔 [PushNotificationService] User accepted notifications: true`
   - If denied: `🔔 [PushNotificationService] User accepted notifications: false`

5. **Device Registers with OneSignal**
   - Device should appear in OneSignal Dashboard → **Audience** → **All Users**
   - Status should change from "Never Subscribed" to "Subscribed" (if permission granted)

---

## 🧪 Testing on First Run

### ⚠️ Important: Use a Physical Device!

**Push notifications DO NOT work on iOS Simulator.** You must test on a real iPhone/iPad.

### Step-by-Step Test Process

1. **Build & Run on Physical Device**
   ```bash
   # Connect your iPhone via USB or ensure it's on the same WiFi
   # In Xcode, select your device as the run destination
   # Build and Run (⌘R)
   ```

2. **Watch Xcode Console**
   - Open the Console in Xcode (View → Debug Area → Activate Console)
   - Or use the bottom panel console
   - Filter for "PushNotificationService" or "OneSignal"

3. **Check Initialization Log**
   - Should see: `✅ [PushNotificationService] OneSignal initialized with App ID: e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a`
   - If you see: `⚠️ [PushNotificationService] OneSignalAppID not found in Info.plist` → Check Info.plist

4. **Sign In to Your App**
   - Complete the authentication flow
   - Should see: `🔔 [PushNotificationService] Linked device to User ID: [uuid]`

5. **Grant Notification Permission**
   - System dialog should appear
   - Tap "Allow"
   - Should see: `🔔 [PushNotificationService] User accepted notifications: true`

6. **Verify in OneSignal Dashboard**
   - Go to [OneSignal Dashboard](https://app.onesignal.com/)
   - Navigate to **Audience** → **All Users**
   - You should see your device listed
   - Status should be "Subscribed"

---

## ✅ Expected Console Output (Successful Flow)

```
✅ [PushNotificationService] OneSignal initialized with App ID: e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a
🔔 [PushNotificationService] Linked device to User ID: abc123-def456-...
🔔 [PushNotificationService] User accepted notifications: true
```

---

## ❌ Common Issues & Solutions

### Issue 1: "OneSignalAppID not found in Info.plist"
**Solution:**
- Open `TuneTown/Info.plist`
- Verify the key is: `OneSignalAppID` (case-sensitive)
- Verify the value is: `e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a`

### Issue 2: Permission Dialog Doesn't Appear
**Possible reasons:**
- User already denied permission (check Settings → Tune64 → Notifications)
- Running on simulator (permissions don't work on simulator)
- App crashed before reaching `loginUser()` call

**Solution:**
- Check Settings → Tune64 → Notifications
- Reset permissions: Delete app, reinstall, or go to Settings → General → Transfer or Reset iPhone → Reset → Reset Location & Privacy

### Issue 3: Device Not Appearing in OneSignal Dashboard
**Possible reasons:**
- Permission was denied
- User didn't complete sign-in
- OneSignal hasn't synced yet (wait 1-2 minutes)

**Solution:**
- Check console logs for errors
- Verify permission was granted
- Wait a few minutes and refresh the dashboard

### Issue 4: Build Errors
**Common causes:**
- OneSignal package not added to targets
- Missing capabilities in Xcode
- NSE target not configured

**Solution:**
- Verify OneSignalFramework is added to TuneTown target
- Verify OneSignalExtension is added to NSE target
- Check all capabilities are added in Signing & Capabilities

---

## 🔍 Quick Verification Commands

### Check if App ID is Set Correctly
```bash
# From project root
grep -A 1 "OneSignalAppID" TuneTown/Info.plist
```

Should output:
```
<key>OneSignalAppID</key>
<string>e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a</string>
```

### Check OneSignal Package is Added
In Xcode:
1. Select project in navigator
2. Select TuneTown target
3. Go to "General" tab
4. Check "Frameworks, Libraries, and Embedded Content"
5. Should see "OneSignalFramework"

---

## 📱 What Happens After Successful Registration

Once everything is registered correctly:

1. **Device is linked** - OneSignal knows this device belongs to your Supabase user ID
2. **Notifications can be sent** - You can send notifications targeting your user ID via Edge Function
3. **Rich notifications work** - NSE will process images and attachments
4. **Confirmed delivery** - OneSignal will track when notifications are received
5. **Foreground suppression** - Notifications won't show while playing games

---

## 🎯 Next Steps After First Run

Once you confirm everything is working:

1. **Send a Test Notification**
   - Use OneSignal Dashboard → Messages → New Push
   - Or use the Edge Function via curl/Postman

2. **Set Up Database Webhook** (optional)
   - For automated high score notifications

3. **Test Deep Linking**
   - Send a notification with `drop_id` in data
   - Tap notification and verify it opens the correct drop

---

## ✅ Success Indicators

You'll know everything is working when:

- ✅ Console shows successful initialization and linking
- ✅ Permission prompt appears and user grants it
- ✅ Device appears in OneSignal Dashboard as "Subscribed"
- ✅ You can send a test notification and receive it on device
- ✅ No errors in Xcode console related to OneSignal

---

**Ready to test?** Build and run on a physical device, then check the console output and OneSignal Dashboard!
