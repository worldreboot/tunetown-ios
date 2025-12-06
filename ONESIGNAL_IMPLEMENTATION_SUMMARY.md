# OneSignal Push Notifications Implementation Summary

## ✅ Implementation Complete

OneSignal push notifications have been successfully integrated into your iOS app. Here's what was implemented:

## Files Created

### iOS App Files

1. **`TuneTown/Services/PushNotificationService.swift`**
   - Main service for OneSignal integration
   - Handles initialization, user linking, and notification event handling
   - Suppresses notifications while user is actively playing games

2. **`TuneTown/Services/GameState.swift`**
   - Simple singleton to track game state
   - Used to suppress notifications during active gameplay

### Edge Functions

3. **`tune64/supabase/functions/send-push/index.ts`**
   - Generic push notification sender using OneSignal API
   - Secured with Service Role Key authentication
   - Targets users by Supabase UUID (external_id)

4. **`tune64/supabase/functions/process-high-score/index.ts`**
   - Automated notification trigger for high score events
   - Checks if new score beats previous high score
   - Sends "dethroned" notification to the previous champion

## Files Modified

1. **`TuneTown/App/AppDelegate.swift`**
   - Added OneSignal initialization on app launch

2. **`TuneTown/App/ContentView.swift`**
   - Added OneSignal user linking after authentication
   - Added OneSignal logout on session failure

3. **`TuneTown/Views/RhythmGameView.swift`**
   - Added game state tracking (start/stop) for notification suppression

4. **`TuneTown/Views/SettingsMenu.swift`**
   - Added OneSignal logout on account deletion

5. **`TuneTown/Info.plist`**
   - Added `OneSignalAppID` key (placeholder - needs to be replaced with actual App ID)

## Setup Required

### 1. Apple Developer Portal
- [ ] Create APNs key (.p8 file)
- [ ] Note your Team ID

### 2. OneSignal Dashboard
- [ ] Create new iOS app
- [ ] Upload .p8 file
- [ ] Enter Team ID and Bundle ID
- [ ] Copy App ID and REST API Key

### 3. Xcode Configuration
- [ ] Add OneSignalXCFramework via Swift Package Manager
- [ ] Replace `YOUR_ONESIGNAL_APP_ID` in Info.plist with actual App ID
- [ ] Enable Push Notifications capability

### 4. Supabase Configuration
- [ ] Set secrets:
  ```bash
  supabase secrets set ONESIGNAL_APP_ID=your_app_id
  supabase secrets set ONESIGNAL_API_KEY=your_api_key
  ```
- [ ] Deploy Edge Functions:
  ```bash
  supabase functions deploy send-push
  supabase functions deploy process-high-score
  ```

### 5. Database Webhook (Optional - for automated notifications)
- [ ] Create webhook in Supabase Dashboard
- [ ] Table: `rhythm_game_runs`
- [ ] Event: `INSERT`
- [ ] URL: `https://YOUR_PROJECT.supabase.co/functions/v1/process-high-score`
- [ ] Headers: `Authorization: Bearer YOUR_SERVICE_ROLE_KEY`

## How It Works

### Flow Diagram

```
App Launch
  ↓
OneSignal Initializes (AppDelegate)
  ↓
User Authenticates (ContentView)
  ↓
Device Linked to User ID (OneSignal.login)
  ↓
[User Plays Game]
  ↓
Score Submitted → Database Webhook Triggers
  ↓
process-high-score Checks for New High Score
  ↓
If High Score Beaten → send-push Called
  ↓
OneSignal Sends Notification to Dethroned User
```

### Key Features

1. **User Linking**: Device is linked to Supabase UUID via `OneSignal.login(userId)`
2. **Foreground Suppression**: Notifications are suppressed while `GameState.shared.isPlaying == true`
3. **Deep Linking**: Notification data can include `drop_id` for opening specific drops
4. **Security**: Edge Functions require Service Role Key authentication
5. **Automated Triggers**: Database webhooks automatically trigger notifications

## Testing Checklist

- [ ] OneSignal initializes on app launch (check console logs)
- [ ] Device links to user after authentication
- [ ] Manual notification test via Edge Function
- [ ] High score notification triggers when score is beaten
- [ ] Notifications are suppressed during active gameplay
- [ ] Deep linking works when notification is tapped
- [ ] OneSignal logout works on sign out

## Next Steps

1. **Complete Setup**: Follow the setup guide in `ONESIGNAL_SETUP_GUIDE.md`
2. **Test on Physical Device**: Push notifications don't work on simulators
3. **Customize Messages**: Edit notification text in `process-high-score/index.ts`
4. **Add More Triggers**: Extend to other events (trades, crates, etc.)
5. **User Preferences**: Add notification settings in user profile

## Troubleshooting

See `ONESIGNAL_SETUP_GUIDE.md` for detailed troubleshooting steps.

## Documentation

- **Setup Guide**: `ONESIGNAL_SETUP_GUIDE.md` - Complete step-by-step setup instructions
- **This Summary**: Overview of implementation
