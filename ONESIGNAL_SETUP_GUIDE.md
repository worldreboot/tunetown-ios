# OneSignal Push Notifications Setup Guide

This guide walks you through setting up OneSignal push notifications for your iOS app.

## Phase 1: Apple & OneSignal Configuration

### 1. Apple Developer Portal Setup

1. Go to [Apple Developer Portal](https://developer.apple.com/account/resources/identifiers/list/key)
2. Navigate to **Certificates, Identifiers & Profiles** → **Keys**
3. Click the **+** button to create a new key
4. Give it a name (e.g., "TuneTown Push Notifications")
5. Enable **Apple Push Notifications service (APNs)**
6. Click **Configure** next to APNs (this opens configuration options):
   - **Environment**: Select **Sandbox & Production** (recommended - works for both development and production)
   - **Key Restriction**: Select **Team Scoped (All Topics)** (allows the key to work with all apps in your team) OR **Topic Specific** if you want to limit it to specific Bundle IDs
7. Click **Continue** and **Register**
8. **Download the `.p8` file** - **Keep this safe, you can only download it once!**
9. **Note your Key ID** - This is shown on the key details page (usually a 10-character string like `ABC123DEFG`). You'll need this for OneSignal configuration.
10. Note your **Team ID** (found in the top right of the Apple Developer portal)

### 2. OneSignal Dashboard Setup

1. Go to [OneSignal Dashboard](https://app.onesignal.com/)
2. Create a new account or sign in
3. Click **New App/Website**
4. Select **Apple iOS (APNs)**
5. Enter your app details:
   - **App Name**: TuneTown
   - **Bundle ID**: `com.liglius.tunetown`
6. Configure APNs authentication:
   - **Authentication Method**: Select **.p8 Auth Key (Recommended)**
   - **.p8 File**: Upload your `.p8` file from Apple Developer Portal
   - **Key ID (Configure Option)**: Enter the Key ID from step 8 above. This is the identifier for your APNs key - you'll see it displayed in the Apple Developer Portal on the key details page (usually a 10-character string like `ABC123DEFG`). **This is what goes in the "Configure" field.**
   - **Team ID**: Enter your Team ID (from Apple Developer Portal, shown in top-right corner)
   - **Bundle ID**: `com.liglius.tunetown`
7. Click **Save** or **Save & Continue**
8. **Copy your App ID** (you'll need this for Info.plist)
9. Go to **Settings** → **Keys & IDs**
10. **Copy your REST API Key** (you'll need this for Supabase secrets)

## Phase 2: iOS App Configuration

Following the [official OneSignal iOS SDK setup guide](https://documentation.onesignal.com/docs/en/ios-sdk-setup).

### 1. Add OneSignal Package

1. Open your Xcode project (the `.xcworkspace` file)
2. Go to **File** → **Add Package Dependencies...**
3. Enter: `https://github.com/OneSignal/OneSignal-iOS-SDK`
4. Select the **onesignal-ios-sdk** package and click **Add Package**
5. **Important**: Choose Package Products for OneSignal-iOS-SDK:
   - **OneSignalFramework** → Add to your **TuneTown** App Target (required)
   - **OneSignalExtension** → We'll add this to the Notification Service Extension in step 5
   - **OneSignalInAppMessages** → Optional, but recommended for in-app messaging

### 2. Add Push Notifications Capability

The Push Notifications capability allows your app to register a push token and receive notifications.

1. In Xcode, select your **TuneTown** app target
2. Go to **Signing & Capabilities** tab
3. Click **+ Capability** button
4. Add **Push Notifications** capability

### 3. Add Background Modes Capability

This enables your app to wake in the background when push notifications arrive.

1. In the same **Signing & Capabilities** tab
2. Click **+ Capability** button
3. Add **Background Modes** capability
4. Enable **Remote notifications** checkbox

### 4. Add App Group Capability

App Groups allow data sharing between your app and the Notification Service Extension. Required for Confirmed Delivery and Badges.

1. In the same **Signing & Capabilities** tab
2. Click **+ Capability** button
3. Add **App Groups** capability
4. In the App Groups capability, click the **+** button
5. Add a new container ID in format: `group.your_bundle_id.onesignal`
   - Keep **`group.`** prefix and **`.onesignal`** suffix
   - Replace **`your_bundle_id`** with your app's bundle identifier
   - For example, if your bundle ID is `com.liglius.tunetown`, the container name should be: `group.com.liglius.tunetown.onesignal`

**Important**: Your App Group name must exactly match your bundle ID's spelling and capitalization across all targets.

### 5. Add Notification Service Extension

The Notification Service Extension (NSE) enables rich notifications with images and Confirmed Delivery analytics.

1. In Xcode: **File** → **New** → **Target...**
2. Select **Notification Service Extension**, then click **Next**
3. Set the product name to `OneSignalNotificationServiceExtension` and press **Finish**
4. Press **Don't Activate** on the Activate scheme prompt (you want to keep debugging your main app)
5. Set the **OneSignalNotificationServiceExtension** Minimum Deployment Target to match your main app (iOS 15+ recommended)

### 6. Add OneSignalExtension to NSE Target

1. Go to **File** → **Add Package Dependencies...** (if not already added)
2. Make sure the OneSignal package is added
3. Select your **OneSignalNotificationServiceExtension** target
4. Go to **General** tab → **Frameworks, Libraries, and Embedded Content**
5. Click **+** button
6. Select **OneSignalExtension** and click **Add**

### 7. Add NSE Target to App Group

Use the same App Group ID you added in step 4.

1. Select the **OneSignalNotificationServiceExtension** target
2. Go to **Signing & Capabilities** tab
3. Add **App Groups** capability
4. Add the exact same group ID from step 4 (e.g., `group.com.liglius.tunetown.onesignal`)

### 8. Update NSE Code

1. Navigate to the **OneSignalNotificationServiceExtension** folder in your project
2. Find the `NotificationService.swift` file
3. Replace its contents with the code from `OneSignalNotificationServiceExtension/NotificationService.swift` (this file has already been created for you)

**Note**: The Notification Service Extension code has been pre-created in the project. If Xcode created its own template, replace it with the provided code.

### 9. Update Info.plist

The `OneSignalAppID` key has already been added to `Info.plist`. Replace `YOUR_ONESIGNAL_APP_ID` with your actual OneSignal App ID from the dashboard:

```xml
<key>OneSignalAppID</key>
<string>YOUR_ONESIGNAL_APP_ID</string>
```

**Note**: You can also read the App ID from code instead of Info.plist. The current implementation reads it from Info.plist, which is fine.

## Phase 3: Supabase Configuration

### 1. Set OneSignal Secrets

Run these commands in your terminal (from the `tune64` directory):

```bash
supabase secrets set ONESIGNAL_APP_ID=your_app_id_here
supabase secrets set ONESIGNAL_API_KEY=your_rest_api_key_here
```

Replace:
- `your_app_id_here` with your OneSignal App ID
- `your_rest_api_key_here` with your OneSignal REST API Key

### 2. Deploy Edge Functions

Deploy the new Edge Functions:

```bash
cd tune64
supabase functions deploy send-push
supabase functions deploy process-high-score
```

## Phase 4: Database Webhook Setup (Automated Notifications)

To automatically send notifications when someone beats a high score, set up a database webhook:

### 1. Create Database Webhook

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

### 2. Verify Webhook

The webhook will automatically trigger whenever a new score is submitted. You can test it by:
1. Playing a rhythm game and submitting a score
2. Checking the Supabase logs: **Edge Functions** → **process-high-score** → **Logs**

## Phase 5: Testing

### 1. Test Push Notification Service

1. Build and run your app on a physical device (push notifications don't work on simulators)
2. Sign in with your account
3. Check the Xcode console for:
   - `✅ [PushNotificationService] OneSignal initialized`
   - `🔔 [PushNotificationService] Linked device to User ID: ...`

### 2. Test Manual Notification

You can test sending a notification manually using the Supabase Edge Function:

```bash
curl -X POST 'https://YOUR_PROJECT_REF.supabase.co/functions/v1/send-push' \
  -H 'Authorization: Bearer YOUR_SERVICE_ROLE_KEY' \
  -H 'Content-Type: application/json' \
  -d '{
    "userIds": ["YOUR_USER_UUID"],
    "title": "Test Notification",
    "message": "This is a test push notification!",
    "data": {
      "drop_id": 123
    }
  }'
```

### 3. Test High Score Notification

1. Play a rhythm game and submit a score
2. Have another user (or use a test account) beat that score
3. You should receive a push notification: "👑 You've been dethroned!"

## Troubleshooting

### Notifications Not Appearing

1. **Check device permissions**: Make sure the app has notification permissions (Settings → TuneTown → Notifications)
2. **Check OneSignal dashboard**: Go to **Audience** → **All Users** to see if your device is registered
3. **Check logs**: Look at Xcode console and Supabase Edge Function logs
4. **Verify App ID**: Make sure `OneSignalAppID` in Info.plist matches your OneSignal App ID

### "Unauthorized" Error in Edge Function

- Make sure you've set the `ONESIGNAL_APP_ID` and `ONESIGNAL_API_KEY` secrets in Supabase
- Verify the `SUPABASE_SERVICE_ROLE_KEY` is being used correctly in the webhook

### Device Not Linking to User

- Make sure `PushNotificationService.shared.loginUser(userId:)` is called after successful authentication
- Check that the user ID is a valid UUID string

## Implementation Details

### Files Created/Modified

1. **TuneTown/Services/PushNotificationService.swift** - Main OneSignal service
2. **TuneTown/Services/GameState.swift** - Tracks game state to suppress notifications during gameplay
3. **TuneTown/App/AppDelegate.swift** - Initializes OneSignal on app launch
4. **TuneTown/App/ContentView.swift** - Links OneSignal user after authentication
5. **TuneTown/Info.plist** - Added OneSignal App ID
6. **tune64/supabase/functions/send-push/index.ts** - Generic push notification sender
7. **tune64/supabase/functions/process-high-score/index.ts** - Automated high score notifications

### How It Works

1. **App Launch**: OneSignal initializes and requests notification permissions
2. **User Login**: Device is linked to Supabase user ID via `OneSignal.login(userId)`
3. **Score Submission**: When a new score is submitted, the database webhook triggers
4. **High Score Check**: `process-high-score` function checks if the new score beats the previous high score
5. **Notification**: If a high score is beaten, `send-push` is called to notify the dethroned user
6. **Foreground Handling**: Notifications are suppressed while the user is actively playing a game

## Next Steps

- Customize notification messages in `process-high-score/index.ts`
- Add more notification triggers (e.g., trade updates, crate drops)
- Implement deep linking to open specific screens when notifications are tapped
- Add notification preferences in user settings
