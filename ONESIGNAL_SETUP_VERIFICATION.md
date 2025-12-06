# OneSignal Setup Verification Checklist

## ✅ iOS App Setup (Xcode - You've Completed This!)

### Code Configuration
- ✅ **OneSignal App ID** - Set in `Info.plist`: `e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a`
- ✅ **PushNotificationService** - Initializes OneSignal on app launch
- ✅ **AppDelegate** - Calls PushNotificationService.initialize()
- ✅ **ContentView** - Links user after authentication
- ✅ **NotificationService.swift** - NSE code with OneSignalExtension

### Capabilities (In Xcode)
- ✅ **Push Notifications** - Added to TuneTown target
- ✅ **Background Modes** - Remote notifications enabled
- ✅ **App Groups** - `group.com.liglius.tunetown.onesignal` configured

### Notification Service Extension
- ✅ **NSE Target** - OneSignalNotificationServiceExtension created
- ✅ **OneSignalExtension Package** - Added to NSE target
- ✅ **App Group** - Same group ID added to NSE target
- ✅ **NotificationService Code** - Uses OneSignalExtension

---

## ⚠️ Backend Setup (Supabase - Still Needed)

### 1. Set OneSignal Secrets in Supabase

Run these commands from your terminal:

```bash
cd tune64
supabase secrets set ONESIGNAL_APP_ID=e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a
supabase secrets set ONESIGNAL_API_KEY=your_rest_api_key_here
```

**Where to find your REST API Key:**
1. Go to [OneSignal Dashboard](https://app.onesignal.com/)
2. Select your app
3. Go to **Settings** → **Keys & IDs**
4. Copy the **REST API Key**

### 2. Deploy Edge Functions

Deploy the push notification Edge Functions:

```bash
cd tune64
supabase functions deploy send-push
supabase functions deploy process-high-score
```

### 3. (Optional) Set Up Database Webhook for Automated Notifications

To automatically send notifications when someone beats a high score:

1. Go to [Supabase Dashboard](https://supabase.com/dashboard)
2. Select your project
3. Navigate to **Database** → **Webhooks**
4. Click **Create a new webhook**
5. Configure:
   - **Name**: `rhythm_game_high_score_notification`
   - **Table**: `rhythm_game_runs`
   - **Events**: Select **INSERT**
   - **Type**: `HTTP Request`
   - **Method**: `POST`
   - **URL**: `https://YOUR_PROJECT_REF.supabase.co/functions/v1/process-high-score`
   - **HTTP Headers**: 
     ```
     Authorization: Bearer YOUR_SERVICE_ROLE_KEY
     Content-Type: application/json
     ```
6. Click **Save**

---

## 🧪 Testing Checklist

Once backend is configured:

### On Physical Device (Push notifications don't work on simulator)

1. **Build and Run App**
   - [ ] App builds without errors
   - [ ] NSE target builds successfully
   - [ ] No compilation errors

2. **Check Initialization**
   - [ ] Open Xcode console
   - [ ] Look for: `✅ [PushNotificationService] OneSignal initialized with App ID: e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a`

3. **Test User Linking**
   - [ ] Sign in with your account
   - [ ] Look for: `🔔 [PushNotificationService] Linked device to User ID: ...`
   - [ ] Check OneSignal Dashboard → **Audience** → **All Users** - your device should appear

4. **Test Notification Permission**
   - [ ] Permission prompt should appear after sign-in
   - [ ] Tap "Allow"
   - [ ] Check console: `🔔 [PushNotificationService] User accepted notifications: true`

5. **Test Push Notification**
   - [ ] Send a test notification via OneSignal Dashboard or Edge Function
   - [ ] Notification should appear on device
   - [ ] If app is in foreground during gameplay, notification should be suppressed

6. **Test High Score Notification** (if webhook is set up)
   - [ ] Play a rhythm game and submit a score
   - [ ] Have another user beat that score
   - [ ] You should receive: "👑 You've been dethroned!"

---

## 🚨 Common Issues & Solutions

### App Crashes on Launch
- **Check**: OneSignal package is properly added to TuneTown target
- **Check**: OneSignalExtension package is added to NSE target
- **Check**: App Group IDs match exactly in both targets

### Notifications Not Appearing
- **Check**: Device has notification permissions (Settings → TuneTown → Notifications)
- **Check**: App is running on physical device (not simulator)
- **Check**: OneSignal dashboard shows device as "Subscribed"
- **Check**: Supabase secrets are set correctly

### NSE Build Errors
- **Check**: OneSignalExtension package is added to NSE target
- **Check**: Minimum deployment target matches main app
- **Check**: App Group is configured for NSE target

### Edge Function Errors
- **Check**: Supabase secrets are set: `ONESIGNAL_APP_ID` and `ONESIGNAL_API_KEY`
- **Check**: Service Role Key is used in webhook authorization header
- **Check**: Edge Functions are deployed: `supabase functions list`

---

## 📊 Current Status

### ✅ Complete
- iOS app code implementation
- Xcode configuration
- OneSignal App ID configured
- All capabilities added
- NSE target created and configured

### ⏳ Remaining Steps
- [ ] Set Supabase secrets (ONESIGNAL_APP_ID and ONESIGNAL_API_KEY)
- [ ] Deploy Edge Functions
- [ ] (Optional) Set up database webhook
- [ ] Test on physical device

---

## 🎯 Next Steps

1. **Get your OneSignal REST API Key** from the dashboard
2. **Set the Supabase secrets** (commands above)
3. **Deploy the Edge Functions** (commands above)
4. **Test on a physical device**

Once you complete the backend setup, you'll be able to send and receive push notifications!
