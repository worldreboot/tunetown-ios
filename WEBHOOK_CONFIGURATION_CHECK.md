# Webhook Configuration Verification Checklist

Since user identification is working, let's verify the webhook is properly configured in Superwall Dashboard.

## ✅ Step-by-Step Verification

### 1. Navigate to Webhooks

1. Go to: **Superwall Dashboard** → **Integrations** → **Webhooks**
2. Do you see a webhook listed? 
   - [ ] Yes, I see a webhook
   - [ ] No, I need to create one

---

### 2. Check Webhook Status

Click on your webhook. Verify:

**Status/State:**
- [ ] **Active** ✅ (this is what you want)
- [ ] **Paused** ❌ (if paused, webhooks won't send - click "Resume")
- [ ] **Disabled** ❌ (if disabled, webhooks won't send - click "Enable")

---

### 3. Verify Webhook URL

Check the **Webhook URL** field:

**Should be:**
```
https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook
```

**Verify:**
- [ ] URL matches exactly (no trailing slash, no typos)
- [ ] Uses `https://` (not `http://`)
- [ ] No extra spaces or characters

**Test the endpoint manually:**
```bash
curl -X POST https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook \
  -H "Content-Type: application/json" \
  -d '{"test": "data"}'
```

Expected: Should return `400 Bad Request` (that's okay - it means the endpoint exists but needs proper signature)

---

### 4. Check Events Enabled ⚠️ CRITICAL

In the webhook configuration, scroll to **"Events"** or **"Event Types"** section.

**MUST be enabled:**
- [ ] ✅ **Initial Purchase** ← **THIS IS CRITICAL FOR YOUR BOOST PURCHASE**
- [ ] ✅ Renewal
- [ ] ✅ Uncancellation
- [ ] ✅ Expiration
- [ ] ✅ Cancellation
- [ ] ✅ Billing Issue
- [ ] ✅ Non Renewing Purchase
- [ ] ✅ Subscription Extended
- [ ] ✅ Subscription Paused
- [ ] ✅ Product Change

**If "Initial Purchase" is NOT checked:**
- ❌ That's why no webhook was sent!
- ✅ Check the box and save

---

### 5. Check Webhook Logs

1. In your webhook page, click **"Webhook Logs"** or **"Delivery Logs"** tab
2. Look for entries around **8:03 PM** (when your transaction completed)

**What to look for:**
- [ ] **No entries at all** = Webhook not triggered (check events enabled)
- [ ] **Failed attempts** = Check error messages (status codes, timeouts)
- [ ] **Pending attempts** = Webhook queued but not delivered yet
- [ ] **Successful (200 OK)** = Webhook sent successfully

**If you see failed attempts:**
- Note the error code (400, 500, timeout, etc.)
- Check the error message
- This tells us why delivery failed

---

### 6. Verify Signing Secret

1. In webhook configuration, find the **"Signing Secret"** or **"Webhook Secret"**
2. Copy it
3. Compare with Supabase secret:
   - Supabase Dashboard → Project Settings → Edge Functions → Secrets
   - Compare `SUPERWALL_WEBHOOK_SECRET` with Superwall's signing secret

**Verify:**
- [ ] Secrets match exactly
- [ ] No extra spaces or characters

**If they don't match:**
1. Copy signing secret from Superwall
2. Update Supabase secret: `SUPERWALL_WEBHOOK_SECRET`
3. Redeploy edge function:
   ```bash
   cd tune64
   supabase functions deploy superwall-webhook
   ```

---

## Common Issues & Fixes

### Issue 1: "Initial Purchase" Event Not Enabled

**Symptom:** Transaction detected, but no webhook sent

**Fix:**
1. Go to webhook configuration
2. Find "Events" section
3. ✅ Check "Initial Purchase"
4. Save webhook

---

### Issue 2: Webhook Paused/Disabled

**Symptom:** Webhook configured but not sending

**Fix:**
1. Check webhook status
2. If paused/disabled, click "Resume" or "Enable"
3. Verify status shows "Active"

---

### Issue 3: Webhook URL Incorrect

**Symptom:** Webhook logs show connection errors or timeouts

**Fix:**
1. Verify URL is exactly: `https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook`
2. Test endpoint manually (curl command above)
3. Update URL if incorrect and save

---

### Issue 4: Signing Secret Mismatch

**Symptom:** Webhook logs show `400 Invalid signature` or verification failed

**Fix:**
1. Copy signing secret from Superwall dashboard
2. Update in Supabase: `SUPERWALL_WEBHOOK_SECRET`
3. Redeploy edge function:
   ```bash
   cd tune64
   supabase functions deploy superwall-webhook
   ```

---

## Test Webhook Delivery

After verifying configuration, test webhook delivery:

### Option 1: Use Superwall Test Feature

1. In webhook configuration, look for **"Test Webhook"** or **"Send Test Event"** button
2. Click it
3. Check:
   - Supabase edge function logs for test event
   - Superwall webhook logs for delivery status

### Option 2: Make Another Test Purchase

1. Ensure all configuration is correct
2. Make another test purchase
3. Monitor:
   - Superwall webhook logs (should show delivery attempt)
   - Supabase edge function logs (should show webhook received)

---

## Quick Checklist

Before testing again, verify:

- [ ] Webhook exists in Superwall dashboard
- [ ] Webhook status is **Active** (not paused/disabled)
- [ ] Webhook URL is correct
- [ ] ✅ **"Initial Purchase" event is ENABLED** ⚠️ CRITICAL
- [ ] Signing secret matches Supabase secret
- [ ] Webhook logs show delivery attempts (or test feature works)

---

## If Still Not Working

If webhook is configured correctly but still not sending:

1. **Check Superwall Support Documentation**
   - There may be platform-specific requirements
   - Check if TestFlight sandbox purchases require special configuration

2. **Contact Superwall Support**
   - Provide:
     - Transaction ID from Recent Events
     - Webhook configuration screenshot
     - Timeline of events

3. **Check Supabase Function Status**
   ```bash
   cd tune64
   supabase functions list
   # Verify superwall-webhook is deployed
   ```

4. **Check Network/Firewall**
   - Ensure Supabase endpoint is publicly accessible
   - No firewall blocking Superwall's IPs

---

## Most Likely Issue

Based on your symptoms (transaction detected, user identified, but no webhook), the **most likely issue** is:

**❌ "Initial Purchase" event is NOT enabled in webhook configuration**

**Fix:**
1. Go to Superwall Dashboard → Integrations → Webhooks
2. Click your webhook
3. Find "Events" section
4. ✅ Check "Initial Purchase"
5. Save

This is the #1 reason webhooks don't send even when transactions are detected!
