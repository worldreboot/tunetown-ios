# Webhook Configuration Correct But Not Sending - Debug Steps

Your webhook configuration looks correct:
- ✅ URL is correct
- ✅ All events enabled (including Initial Purchase)
- ✅ User identification working

But webhook still didn't send. Let's debug:

---

## Step 1: Check Webhook Logs in Superwall Dashboard

**Critical**: This tells us if Superwall even tried to send the webhook.

1. **Go to**: Superwall Dashboard → Integrations → Webhooks → "Tune64 Webhook"
2. **Click "Webhook Logs" tab** (or "Delivery Logs")
3. **Look for entries around 8:03 PM** (when your transaction completed)

**What you might see:**

### Scenario A: No Log Entries At All
- **Meaning**: Superwall didn't attempt to send webhook
- **Possible causes**:
  - Webhook paused/disabled (check webhook status)
  - Delay in processing (wait 5-10 minutes)
  - Superwall-side issue

### Scenario B: Failed Delivery Attempts
- **Look for**: HTTP status codes (400, 500, timeout)
- **Error messages** tell us what failed
- **Common errors**:
  - `400 Bad Request` = Signature verification failed (secret mismatch)
  - `500 Server Error` = Edge function error
  - `Timeout` = Edge function too slow
  - `Connection refused` = Endpoint not accessible

### Scenario C: Pending/Queued
- **Meaning**: Webhook queued but not delivered yet
- **Action**: Wait a few minutes, refresh logs

---

## Step 2: Check Webhook Status (Not Visible in Config Screen)

The configuration screen shows settings, but not the actual status.

1. **Go to**: Integrations → Webhooks
2. **Look at the webhook list** (before clicking into details)
3. **Check status indicator**:
   - ✅ Green/Active = Webhook enabled
   - ⚠️ Yellow/Paused = Webhook paused (won't send)
   - ❌ Red/Disabled = Webhook disabled

**If paused/disabled:**
- Click to open webhook
- Click "Resume" or "Enable" button
- Save

---

## Step 3: Test Webhook Endpoint Manually

Verify your Supabase endpoint is accessible:

```bash
# Test 1: Basic connectivity
curl -X POST https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook \
  -H "Content-Type: application/json" \
  -d '{"test": "data"}'

# Expected: Should return 400 Bad Request (because signature is missing/invalid)
# If you get connection error, endpoint might not be accessible
```

**If connection fails:**
- Edge function might not be deployed
- Network/firewall blocking Superwall IPs
- Supabase service issue

**Check deployment:**
```bash
cd tune64
supabase functions list
# Should show superwall-webhook in the list
```

---

## Step 4: Check Supabase Edge Function Logs

See if webhook reached your function (even if it failed):

```bash
cd tune64
supabase functions logs superwall-webhook --limit 50
```

**Look for:**
- `📦 Webhook event:` entries around 8:03 PM
- Error messages
- "Webhook verification failed" messages

**If NO logs at all:**
- Webhook never reached Supabase
- Check Superwall webhook logs (Step 1)
- Check endpoint accessibility (Step 3)

**If logs show errors:**
- Fix the specific error (signature, database, etc.)

---

## Step 5: Verify Webhook Secret Matches

Even if configuration looks right, secrets might not match:

1. **Get signing secret from Superwall:**
   - Webhook configuration page
   - Look for "Signing Secret" or "Webhook Secret"
   - Copy it

2. **Compare with Supabase:**
   - Supabase Dashboard → Project Settings → Edge Functions → Secrets
   - Check `SUPERWALL_WEBHOOK_SECRET`
   - Compare character-by-character

3. **If they don't match:**
   ```bash
   # Update Supabase secret (in dashboard)
   # Then redeploy function
   cd tune64
   supabase functions deploy superwall-webhook
   ```

---

## Step 6: Check for Delays

Superwall processes transactions asynchronously. Webhooks can be delayed:

- **Normal delay**: 10-60 seconds
- **Long delay**: 2-5 minutes (rare but possible)
- **Very long delay**: Up to 15 minutes (network issues)

**Action**: Check webhook logs 5-10 minutes after purchase to see if it eventually sent.

---

## Step 7: Use Superwall Test Feature

Test if webhook delivery works at all:

1. **In webhook configuration**, look for:
   - "Test Webhook" button
   - "Send Test Event" button
   - Or similar test functionality

2. **Click it** and check:
   - Superwall webhook logs show delivery attempt
   - Supabase edge function logs show test event received
   - Response status in Superwall logs

**If test fails:**
- Configuration or endpoint issue
- Fix based on error message

**If test succeeds:**
- Webhook delivery works
- Issue might be specific to that transaction
- Or delay in processing

---

## Most Likely Issues (Based on Your Setup)

Since your config is correct, most likely:

### 1. Webhook Paused (Check Status)
- Webhook might be paused even though config is correct
- Check webhook list for status indicator

### 2. Delay in Processing
- Superwall might still be processing
- Wait 5-10 minutes and check logs again

### 3. Endpoint Not Accessible
- Edge function might not be deployed
- Network issue blocking Superwall IPs

### 4. Secret Mismatch
- Secret in Supabase doesn't match Superwall
- Webhook rejected during verification

---

## Action Items

**Right now, check:**

1. ✅ **Superwall Dashboard → Webhooks → Tune64 Webhook → Webhook Logs**
   - Are there ANY entries around 8:03 PM?
   - What do they show? (success, failure, nothing?)

2. ✅ **Check webhook status** (in webhook list, not config screen)
   - Is it Active, Paused, or Disabled?

3. ✅ **Check Supabase logs:**
   ```bash
   cd tune64
   supabase functions logs superwall-webhook --limit 50 | grep -E "(Webhook|Updated|error|Error)"
   ```

4. ✅ **Test webhook endpoint:**
   ```bash
   curl -X POST https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook \
     -H "Content-Type: application/json" \
     -d '{"test": "data"}'
   ```

---

## Share Results

Please share:
1. What you see in **Webhook Logs** tab (any entries? errors?)
2. Webhook **status** (Active/Paused/Disabled)
3. Any entries in **Supabase edge function logs**
4. Result of **curl test** command

This will help pinpoint the exact issue!
