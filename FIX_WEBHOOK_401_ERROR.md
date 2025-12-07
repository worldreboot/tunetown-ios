# Fix: Webhook 401 Unauthorized Error

## Problem

Your Superwall webhooks are returning **401 Unauthorized** errors because Supabase Edge Functions require JWT authentication by default, but Superwall webhooks use **Svix signatures** (not Supabase JWTs).

## Root Cause

- Supabase Edge Functions default to `verify_jwt = true`
- Superwall sends webhooks with Svix signatures (not Supabase JWT tokens)
- Supabase platform layer rejects requests with 401 **before** your function code runs
- Your function code never executes, so it can't verify the Svix signature

## Solution

Disable JWT verification for the `superwall-webhook` function since webhooks use Svix signature verification instead.

### Step 1: Configuration Updated ✅

I've already updated `tune64/supabase/config.toml` to add:

```toml
[functions.superwall-webhook]
verify_jwt = false
```

This tells Supabase to skip JWT verification for this function, allowing Superwall's Svix-signed requests through.

### Step 2: Redeploy the Function

You need to redeploy the function for the configuration change to take effect:

```bash
cd tune64
supabase functions deploy superwall-webhook
```

### Step 3: Verify Fix

After redeploying:

1. **Wait a few minutes** for Superwall to retry (it should automatically retry failed webhooks)
2. **Check Superwall Dashboard** → Webhooks → Logs
   - Should show `200 OK` instead of `401`
3. **Check Supabase logs**:
   ```bash
   cd tune64
   supabase functions logs superwall-webhook --limit 10
   ```
   - Should show successful webhook processing
   - Should see: `📦 Webhook event: product_change, ...`
   - Should see: `✅ Updated entitlement: ...`

---

## Security Note

**This is safe** because:
- ✅ Your function still verifies requests using **Svix signatures** (line 76-81)
- ✅ Only requests with valid Svix signatures from Superwall will be processed
- ✅ Invalid requests will return `400 Invalid signature`
- ✅ JWT verification is replaced by Svix signature verification (which is more appropriate for webhooks)

**The function is still secure** - we're just changing from JWT verification (Supabase) to Svix signature verification (Superwall), which is the correct approach for webhooks.

---

## What Changed

### Before:
```
Superwall Request → Supabase Platform (requires JWT) → ❌ 401 Rejected
                    (never reaches your function)
```

### After:
```
Superwall Request → Supabase Platform (JWT check skipped) → Your Function → Svix Verification → ✅ 200 OK
```

---

## Alternative: Manual Retry in Superwall Dashboard

If you want to test immediately without waiting for automatic retry:

1. Go to Superwall Dashboard → Integrations → Webhooks
2. Find the failed webhook attempts
3. Some dashboards allow "Retry" or "Resend" buttons
4. After redeploy, retry will succeed

---

## Verification Checklist

After redeploying, verify:

- [ ] Function redeployed successfully
- [ ] New webhook attempts show `200 OK` (not `401`)
- [ ] Supabase logs show webhook events being processed
- [ ] Database `user_entitlements` table gets updated
- [ ] No more `401` errors in Superwall webhook logs

---

## If Still Getting 401 After Redeploy

1. **Verify config.toml was saved** with `verify_jwt = false`
2. **Check deployment logs** for any errors
3. **Wait 2-3 minutes** for Supabase to apply configuration changes
4. **Check Supabase Dashboard** → Edge Functions → superwall-webhook
   - Verify function is deployed
   - Check if there are any function-level settings that override config

---

## Summary

✅ **Fixed**: Added `verify_jwt = false` to config.toml
⏳ **Next**: Redeploy function with `supabase functions deploy superwall-webhook`
✅ **Result**: Webhooks will work because Svix signature verification handles security
