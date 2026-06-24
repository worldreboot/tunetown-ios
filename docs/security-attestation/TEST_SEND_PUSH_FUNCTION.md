# Testing the send-push Edge Function

## ✅ Function Status

The `send-push` function is **deployed and active** (version 2).

## 🧪 How to Test

### Prerequisites

1. **OneSignal secrets are set** in Supabase:
   ```bash
   cd tune64
   supabase secrets set ONESIGNAL_APP_ID=e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a
   supabase secrets set ONESIGNAL_API_KEY=your_rest_api_key
   ```

2. **You have a test user** that:
   - Has signed into the app on a physical device
   - Has granted notification permissions
   - Has their device linked to OneSignal (via `OneSignal.login(userId)`)

3. **You have your Service Role Key** from Supabase Dashboard

### Method 1: Using the Test Script

I've created a test script for you:

```bash
cd /Users/liggles/Desktop/tunetown-ios
scripts/backend/test-send-push.sh YOUR_SERVICE_ROLE_KEY YOUR_USER_UUID
```

**Example:**
```bash
scripts/backend/test-send-push.sh eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9... 03fd23fd-9952-4b82-9c97-b09413cf5f5f
```

### Method 2: Using curl Directly

```bash
curl -X POST 'https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/send-push' \
  -H 'Authorization: Bearer YOUR_SERVICE_ROLE_KEY' \
  -H 'Content-Type: application/json' \
  -d '{
    "userIds": ["YOUR_USER_UUID"],
    "title": "🧪 Test Notification",
    "message": "This is a test push notification from TuneTown!",
    "data": {
      "drop_id": 123,
      "test": true
    }
  }'
```

### Method 3: Using OneSignal Dashboard

You can also test directly from OneSignal Dashboard:
1. Go to **Messages** → **New Push**
2. Select your app
3. Under **Audience**, select **External User IDs**
4. Enter your Supabase User UUID
5. Compose and send the message

## 📋 Test Checklist

Before testing, verify:

- [ ] OneSignal secrets are set in Supabase
- [ ] Edge function is deployed (`send-push`)
- [ ] Test user has signed into the app on a physical device
- [ ] Test user has granted notification permissions
- [ ] Device is linked to OneSignal (check OneSignal Dashboard → Audience → All Users)
- [ ] You have the Service Role Key

## 🔍 Expected Results

### Success Response (HTTP 200)
```json
{
  "id": "notification-id-here",
  "recipients": 1,
  "errors": null
}
```

### Error Responses

**401 Unauthorized:**
```json
{
  "error": "Unauthorized"
}
```
- **Fix**: Check that you're using the Service Role Key (not anon key)
- **Fix**: Verify the Authorization header format: `Bearer YOUR_KEY`

**500 OneSignal configuration missing:**
```json
{
  "error": "OneSignal configuration missing"
}
```
- **Fix**: Set the OneSignal secrets in Supabase:
  ```bash
  supabase secrets set ONESIGNAL_APP_ID=e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a
  supabase secrets set ONESIGNAL_API_KEY=your_key
  ```

**400 No users specified:**
```json
{
  "error": "No users specified"
}
```
- **Fix**: Make sure `userIds` array is not empty

**OneSignal API Errors:**
- Check the `details` field in the error response
- Common issues:
  - Invalid API key
  - User not found (device not linked to OneSignal)
  - Invalid App ID

## 🐛 Troubleshooting

### Notification Not Received

1. **Check OneSignal Dashboard:**
   - Go to **Audience** → **All Users**
   - Find your user by External ID (Supabase UUID)
   - Verify status is "Subscribed"

2. **Check Device:**
   - Ensure app is installed on a physical device (not simulator)
   - Check notification permissions: Settings → TuneTown → Notifications
   - Try force-quitting and reopening the app

3. **Check Function Logs:**
   - Go to Supabase Dashboard → Edge Functions → send-push → Logs
   - Look for errors or OneSignal API responses

4. **Verify User Linking:**
   - In your app, after sign-in, check Xcode console for:
     `🔔 [PushNotificationService] Linked device to User ID: ...`
   - This confirms the device is linked to the user

### Function Returns 401 Unauthorized

- Make sure you're using the **Service Role Key**, not the anon key
- Format: `Authorization: Bearer YOUR_SERVICE_ROLE_KEY`
- Get it from: Supabase Dashboard → Project Settings → API → service_role key

### Function Returns 500 "OneSignal configuration missing"

- The secrets aren't set or aren't accessible
- Run:
  ```bash
  cd tune64
  supabase secrets set ONESIGNAL_APP_ID=e2d38bfb-fa04-4c14-a8ac-1f568fe51d4a
  supabase secrets set ONESIGNAL_API_KEY=your_rest_api_key
  ```
- Wait a minute for secrets to propagate
- Try again

## 📊 Monitoring

After sending a test notification:

1. **Check OneSignal Dashboard:**
   - Go to **Delivery** → **Sent Messages**
   - Find your test message
   - Check delivery status (delivered, failed, etc.)

2. **Check Supabase Logs:**
   - Edge Functions → send-push → Logs
   - Look for OneSignal API responses

3. **Check Device:**
   - Notification should appear within a few seconds
   - If app is in foreground during gameplay, it should be suppressed

## 🎯 Next Steps After Successful Test

Once you confirm the function works:

1. ✅ Test the automated high score notification (if webhook is set up)
2. ✅ Test deep linking (tap notification and verify it opens the correct drop)
3. ✅ Test foreground suppression (send notification while playing a game)
4. ✅ Monitor OneSignal Dashboard for delivery analytics
