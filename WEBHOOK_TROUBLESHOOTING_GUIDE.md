# Webhook Not Firing - Troubleshooting Guide

## Quick Diagnostic Steps

### Step 1: Check if Superwall Detected the Purchase ✅

**In Superwall Dashboard:**

1. **Go to**: [Superwall Dashboard](https://superwall.com/dashboard) → **Revenue** → **Transactions**
2. **Filter by**:
   - Recent date range (last 24 hours)
   - Your product ID: `com.liglius.tunetown.boost.weekly` or `com.liglius.tunetown.boost.monthly`
   - Environment: `SANDBOX` (TestFlight purchases are sandbox)

3. **Look for**:
   - Transaction with your purchase timestamp
   - Status: Should show as completed
   - User ID: Should match your Supabase UUID

**If you see the transaction:**
- ✅ Superwall detected the purchase
- → Proceed to Step 2

**If you DON'T see the transaction:**
- ❌ Superwall didn't detect the purchase
- → Check iOS app logs (see Step 5)

---

### Step 2: Check Superwall Webhook Logs ✅

**In Superwall Dashboard:**

1. **Go to**: [Superwall Dashboard](https://superwall.com/dashboard) → **Integrations** → **Webhooks**
2. **Click on your webhook** (e.g., "TuneTown Subscriptions")
3. **Check "Webhook Logs" tab**

**Look for**:
- Recent webhook attempts (last hour)
- HTTP Status Code:
  - `200 OK` = Webhook delivered successfully ✅
  - `400`, `500`, etc. = Error occurred ❌
  - `Timeout` = Webhook didn't respond in time
- Response time
- Payload preview (click to see what was sent)

**If webhook shows as sent:**
- ✅ Superwall sent webhook
- → Proceed to Step 3 (check Supabase logs)

**If webhook shows error:**
- Check error message
- Common issues:
  - `400 Invalid signature` → Webhook secret mismatch
  - `500 Server error` → Edge function error
  - `Timeout` → Edge function too slow

**If webhook wasn't sent at all:**
- Check webhook is enabled for the event type
- Verify webhook URL is correct

---

### Step 3: Check Supabase Edge Function Logs ✅

**Check if webhook reached your edge function:**

```bash
cd tune64
supabase functions logs superwall-webhook --limit 50
```

**Look for**:
- Recent log entries around purchase time
- `📦 Webhook event:` logs
- Error messages
- `✅ Updated entitlement:` success messages

**If you see logs:**
- ✅ Webhook reached your function
- Check for errors in logs

**If you see NO logs:**
- ❌ Webhook never reached Supabase
- → Check Superwall webhook configuration (Step 4)

---

### Step 4: Verify Webhook Configuration ✅

**In Superwall Dashboard:**

1. **Go to**: Integrations → Webhooks → Your Webhook
2. **Verify**:
   - **Webhook URL**: `https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook`
   - **Status**: Enabled ✅
   - **Events Enabled**: Should include:
     - ✅ Initial Purchase
     - ✅ Renewal
     - ✅ Uncancellation
     - ✅ Expiration
     - ✅ Cancellation
     - ✅ Billing Issue
     - ✅ Non Renewing Purchase
     - ✅ Subscription Extended
     - ✅ Subscription Paused

3. **Check Signing Secret**:
   - Copy the signing secret from Superwall dashboard
   - Compare with Supabase secret:
     ```bash
     # In Supabase Dashboard → Project Settings → Edge Functions → Secrets
     # Verify SUPERWALL_WEBHOOK_SECRET matches Superwall dashboard secret
     ```

---

### Step 5: Check User Identification ✅

**Critical**: Superwall needs to know the user's UUID to send it in the webhook.

**In iOS App:**

1. **Check Xcode console logs** for:
   ```
   ✅ Superwall identified user: [your-uuid]
   ```

2. **Verify this happened BEFORE the purchase**

**If you DON'T see this log:**
- ❌ User wasn't identified
- Superwall can't send webhook with correct user ID
- **Fix**: Ensure `SuperwallManager.shared.identifyUser()` is called after login

**Check where user identification happens:**
- `TuneTown/App/ContentView.swift` (after login)
- `TuneTown/Views/SplashScreen.swift` (after session restore)

---

### Step 6: Check Product ID Mapping ✅

**Verify the product ID from purchase matches your PRODUCT_MAP:**

**In webhook function** (`tune64/supabase/functions/superwall-webhook/index.ts`):
```typescript
const PRODUCT_MAP = {
  "com.liglius.tunetown.boost.weekly": { entitlement: "boost", kind: "subscription" },
  "com.liglius.tunetown.boost.monthly": { entitlement: "boost", kind: "subscription" },
  // ...
};
```

**Check what product ID Superwall received:**
- In Superwall Dashboard → Revenue → Transactions
- Find your purchase
- Check the "Product ID" field
- Compare with PRODUCT_MAP keys

**If product ID doesn't match:**
- ❌ Webhook will return "Unknown product" (200 OK, but no-op)
- → Add missing product ID to PRODUCT_MAP

---

## Common Issues & Solutions

### Issue 1: User Not Identified

**Symptoms:**
- Webhook sent but `originalAppUserId` is missing or wrong
- Webhook logs show "Missing user id" error

**Solution:**
```swift
// Ensure this is called after login
Task {
    if let user = try? await SupabaseManager.client.auth.session.user {
        SuperwallManager.shared.identifyUser(supabaseUserId: user.id.uuidString)
    }
}
```

**Verify in logs:**
- Look for `✅ Superwall identified user: [uuid]` before purchase

---

### Issue 2: Product ID Mismatch

**Symptoms:**
- Webhook logs show: "Unknown productId: [id]"
- Webhook returns 200 OK but database not updated

**Solution:**
1. Check actual product ID in Superwall dashboard
2. Add to PRODUCT_MAP if missing:
```typescript
"com.liglius.tunetown.boost.weekly": {
  entitlement: "boost",
  kind: "subscription",
},
```

---

### Issue 3: Webhook Secret Mismatch

**Symptoms:**
- Webhook logs in Superwall show: `400 Invalid signature`
- Supabase edge function logs show: "Webhook verification failed"

**Solution:**
1. Get signing secret from Superwall Dashboard → Webhooks → Your Webhook
2. Update Supabase secret:
   - Supabase Dashboard → Project Settings → Edge Functions → Secrets
   - Update `SUPERWALL_WEBHOOK_SECRET`
3. Redeploy edge function (secrets are injected at deploy time):
   ```bash
   cd tune64
   supabase functions deploy superwall-webhook
   ```

---

### Issue 4: Webhook URL Incorrect

**Symptoms:**
- Superwall webhook logs show connection errors
- No requests reach Supabase

**Solution:**
1. Verify webhook URL in Superwall dashboard:
   ```
   https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook
   ```
2. Test endpoint manually:
   ```bash
   curl -X POST https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook \
     -H "Content-Type: application/json" \
     -d '{"test": "data"}'
   ```
   (Should return 400 - that's expected without valid signature)

---

### Issue 5: Purchase Not Detected by Superwall

**Symptoms:**
- No transaction in Superwall Dashboard
- StoreKit transaction completed but Superwall didn't see it

**Possible Causes:**
1. **StoreKit Configuration File**: Local testing doesn't trigger Superwall
   - **Solution**: Use TestFlight with sandbox account

2. **Superwall SDK Not Initialized**:
   - Check `Info.plist` has `SuperwallAPIKey`
   - Check app startup logs: `✅ Superwall SDK configured successfully`

3. **Network Issues**:
   - Superwall needs internet to report purchases
   - Check device has internet connection

---

### Issue 6: Webhook Delayed

**Symptoms:**
- Purchase shows in Superwall but webhook not received yet
- Transaction timestamp is recent

**Wait Time:**
- Webhooks can take 10-60 seconds to deliver
- Superwall processes StoreKit receipts asynchronously

**Solution:**
- Wait 1-2 minutes after purchase
- Check logs again

---

## Diagnostic Commands

### Check Recent Edge Function Logs
```bash
cd tune64
supabase functions logs superwall-webhook --limit 100 | grep -E "(Webhook|Updated|error|Error)"
```

### Check Database for Entitlement
```sql
-- Replace [your-uuid] with your user ID
SELECT * FROM user_entitlements 
WHERE user_id = '[your-uuid]' 
ORDER BY updated_at DESC 
LIMIT 5;
```

### Check Profiles Table Sync
```sql
SELECT id, subscription_tier, pro_tier_expires_at, updated_at
FROM profiles 
WHERE id = '[your-uuid]';
```

---

## Quick Checklist

- [ ] Purchase visible in Superwall Dashboard → Revenue → Transactions?
- [ ] Webhook attempt visible in Superwall Dashboard → Webhooks → Logs?
- [ ] Edge function logs show webhook received?
- [ ] User identified before purchase? (Check iOS logs)
- [ ] Product ID matches PRODUCT_MAP?
- [ ] Webhook URL correct in Superwall dashboard?
- [ ] Webhook secret matches Supabase secret?
- [ ] Webhook events enabled for "Initial Purchase"?
- [ ] Waited 1-2 minutes after purchase?

---

## Next Steps

If webhook still not working after checking all above:

1. **Capture Debug Info:**
   - Screenshot of Superwall transaction
   - Screenshot of Superwall webhook logs
   - Supabase edge function logs
   - iOS app console logs (especially user identification)

2. **Test with Manual Webhook** (see Superwall docs for webhook replay feature)

3. **Contact Support**:
   - Superwall support if purchase not detected
   - Check Supabase status if edge function not receiving requests
