# AppsFlyer Invite Link Tracking - Setup Guide

This guide explains how to track user invites and referrals using AppsFlyer.

## ✅ What's Implemented

### 1. **Invite Link Generation**
- AppsFlyer-tracked invite links generated with user referral IDs
- Links format: `https://tune64.app/invite?referrerId={userId}`
- Automatically tracks attribution when links are clicked

### 2. **Invite Sharing**
- Integrated with existing share functionality
- Tracks which sharing method was used (SMS, share sheet, Instagram, etc.)
- Logs `invite_shared` events to AppsFlyer

### 3. **Referral Tracking**
- Detects when users install via invite links
- Stores referrer ID when attribution data is received
- Processes referrals when users sign up/log in
- Connects with your existing `pending_installs` database table

### 4. **Invite Statistics**
- Displays invite count in Settings → FRIENDS section
- Shows number of friends successfully invited
- Queries `pending_installs` table for claimed installs

## 📱 How It Works

### Sharing an Invite

1. User taps "Share Invite" button
2. `AppsFlyerService.generateInviteLink()` creates a tracked link
3. Link is shared via share sheet, SMS, or other methods
4. `invite_shared` event is logged to AppsFlyer

### Receiving an Invite

1. Friend clicks invite link
2. Link redirects to App Store
3. Friend installs and opens the app
4. AppsFlyer SDK detects the attribution
5. Referrer ID is extracted and stored in `UserDefaults`
6. When friend signs up/logs in, referral is processed

### Processing Referrals

1. When user authenticates, `ContentView` calls `InviteTrackingService.processInviteReferral()`
2. Service checks for pending referrer ID
3. Calls your existing `claim-install` Supabase function
4. Function matches by IP address and marks install as claimed
5. `invite_accepted` event is logged to AppsFlyer
6. Referrer's invite count increases

## 🔧 Configuration

### AppsFlyer OneLink (Optional but Recommended)

For more advanced tracking, you can set up AppsFlyer OneLink templates:

1. **Create OneLink Template** in AppsFlyer dashboard
2. **Add custom parameters** (e.g., `referrerId`)
3. **Update invite link generation**:
   ```swift
   let oneLinkId = "YOUR_ONELINK_TEMPLATE_ID"
   let inviteLink = AppsFlyerService.shared.generateOneLinkInvite(
       referrerUserId: userId,
       oneLinkTemplateId: oneLinkId
   )
   ```

### Deep Link Configuration

Your invite links should support deep linking. Update your `handle-invite-redirect` function to preserve AppsFlyer parameters:

```typescript
// In handle-invite-redirect/index.ts
const referrerId = url.searchParams.get('referrerId');
const afParams = url.searchParams.toString(); // Preserve all AppsFlyer params

// Include in redirect URL or pass to app
const redirectUrl = `${APP_STORE_URL}?${afParams}`;
```

## 📊 Viewing Invite Data

### In Your App

- **Settings → FRIENDS Section**: Shows total friends invited
- Count is pulled from `pending_installs` table (claimed installs)

### In AppsFlyer Dashboard

1. **Events**: See `invite_shared` and `invite_accepted` events
2. **Attribution**: View organic vs non-organic installs
3. **Reports**: Build custom reports for invite performance

### In Your Database

Query `pending_installs` table:

```sql
-- Get all invites for a user
SELECT COUNT(*) 
FROM pending_installs 
WHERE referrer_id = 'USER_ID' 
  AND claimed_at IS NOT NULL;

-- Get pending invites
SELECT COUNT(*) 
FROM pending_installs 
WHERE referrer_id = 'USER_ID' 
  AND claimed_at IS NULL;
```

## 🧪 Testing

### Test Invite Flow

1. **Generate test invite link**:
   ```swift
   let link = AppsFlyerService.shared.generateInviteLink(referrerUserId: "test-user-id")
   print("Invite link: \(link)")
   ```

2. **Open link on test device**:
   - Install app via the link
   - Check console for attribution data
   - Verify referrer ID is stored

3. **Complete sign-up**:
   - Sign up or log in on test device
   - Check console for "Invite referral processed"
   - Verify `pending_installs` table has claimed entry

### Test Invite Count

1. **Open Settings** in app
2. **Check FRIENDS section** for invite count
3. **Verify count matches** database query

## 🔍 Troubleshooting

### Invite Count Shows 0

**Possible causes:**
- No installs have been claimed yet
- Referrer ID mismatch
- IP-based matching failed

**Solutions:**
1. Check `pending_installs` table directly
2. Verify referrer IDs match
3. Check `claim-install` function logs

### Referrals Not Being Processed

**Check:**
1. Is AppsFlyer SDK initialized? Check console logs
2. Is attribution data being received? Look for "Conversion data received"
3. Is referrer ID in attribution? Check deep link parameters
4. Is `claim-install` function working? Check Supabase function logs

### AppsFlyer Events Not Showing

**Check:**
1. Debug mode enabled? (Should be `true` in DEBUG builds)
2. SDK started? Look for "AppsFlyer SDK started" log
3. Network connection? Events need internet
4. Wait time? Events may take a few minutes to appear

## 📈 Advanced Features

### Custom Event Parameters

You can add custom parameters to invite events:

```swift
AppsFlyerService.shared.logInviteShared(
    referrerUserId: userId,
    shareMethod: "sms"
)

// Add custom parameters
AppsFlyerService.shared.logEvent("invite_shared", withValues: [
    "referrer_user_id": userId,
    "share_method": "sms",
    "user_level": "10",
    "has_premium": "false"
])
```

### Reward System

You can add rewards for successful invites:

```swift
InviteTrackingService.shared.processInviteReferral(currentUserId: userId) { success, referrerId in
    if success, let referrerId = referrerId {
        // Give reward to referrer
        // Update in_game_currency, send notification, etc.
    }
}
```

## 🎯 Key Metrics to Track

1. **Invite Shares**: How many invites are shared
2. **Invite Clicks**: How many invite links are clicked
3. **Install Rate**: Percentage of clicks that result in installs
4. **Referral Rate**: Percentage of installs that result in sign-ups
5. **Active Referrers**: Users who have successfully invited friends

## 📝 Next Steps

1. ✅ Test invite flow end-to-end
2. ✅ Verify invite counts display correctly
3. ✅ Set up AppsFlyer OneLink templates (optional)
4. ✅ Configure deep link handling (if needed)
5. ✅ Add invite rewards/incentives (optional)
6. ✅ Create dashboard reports in AppsFlyer

## 🔗 Related Files

- `TuneTown/Services/AppsFlyerService.swift` - AppsFlyer integration
- `TuneTown/Services/InviteTrackingService.swift` - Invite tracking logic
- `TuneTown/Views/ProfileViewComponents.swift` - Share invite UI
- `TuneTown/Views/SettingsMenu.swift` - Invite count display
- `tune64/supabase/functions/claim-install/index.ts` - Backend referral matching

