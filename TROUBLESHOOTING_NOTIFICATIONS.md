# Troubleshooting Push Notifications

## Function is Working ✅
The `send-push` Edge Function is successfully calling OneSignal and receiving a success response. However, if you're not receiving notifications, check the following:

## Common Issues

### 1. Notification Permissions Not Granted
- **Check**: Open iOS Settings → Your App → Notifications
- **Solution**: The app should prompt for permissions when you log in. Make sure you tapped "Allow"

### 2. User Not Linked to OneSignal
- **Check**: Verify that `PushNotificationService.shared.loginUser(userId:)` is being called after authentication
- **Check Xcode console** for: `🔔 [PushNotificationService] Linked device to User ID: ...`
- **Solution**: Make sure you're logged in and the app has successfully authenticated with Supabase

### 3. App is in Foreground
- **Behavior**: Notifications are suppressed while the app is in the foreground (unless actively playing a game, then they're blocked)
- **Solution**: Put the app in the background or close it completely, then send the notification

### 4. Device Not Registered with OneSignal
- **Check Xcode console** for OneSignal initialization logs
- **Check**: Look for `✅ [PushNotificationService] OneSignal initialized`
- **Solution**: Make sure the app has run at least once and initialized OneSignal

### 5. External ID Mismatch
- **Fixed**: The function now normalizes UUIDs to lowercase to match Swift's UUID format
- **Verify**: Check that the UUID you're sending matches the one used when calling `OneSignal.login(userId)`

## Debugging Steps

1. **Check OneSignal Dashboard**:
   - Go to OneSignal Dashboard → Your App → Audience
   - Look for devices with your user's external_id
   - Verify the device is subscribed and has push tokens

2. **Check Xcode Console**:
   - Look for OneSignal logs when sending a notification
   - Check for any error messages
   - Verify the external_id matches

3. **Test with App in Background**:
   - Put the app in the background
   - Send a notification
   - The notification should appear on your lock screen

4. **Verify Permissions**:
   - iOS Settings → Your App → Notifications
   - Make sure "Allow Notifications" is enabled

## OneSignal API Response Interpretation

- `"id": "..."` - Notification was created successfully
- `"external_id": null` - This is just metadata, not an error
- `"errors": [...]` - These indicate issues (e.g., "All included players are not subscribed")

If you see `"All included players are not subscribed"`, it means:
- The user hasn't granted notification permissions, OR
- The device hasn't registered with OneSignal, OR
- The external_id doesn't match any registered device

## Next Steps

1. Deploy the updated function (with lowercase UUID normalization)
2. Make sure you're logged in to the app
3. Grant notification permissions if prompted
4. Put the app in the background
5. Test again
