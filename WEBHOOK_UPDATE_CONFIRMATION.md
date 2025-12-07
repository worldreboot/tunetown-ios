# Webhook Should Work Now - Testing Guide

## ✅ What Was Fixed

**SDK Updated**: 4.0.0 → 4.10.6
- ✅ Now supports `originalAppUserId` (requires 4.5.2+)
- ✅ This was the missing piece preventing webhooks

**Why It Will Work Now:**

1. **SDK Version**: 4.10.6 (well above 4.5.2 requirement) ✅
2. **User Identification**: Already working ✅
3. **Webhook Configuration**: Already correct ✅
4. **TestFlight Method**: Already correct ✅

---

## ⚠️ Important: Old Purchase Won't Retrigger

**The purchase you made earlier** (at 8:03 PM) **will NOT trigger a webhook retroactively** because:
- It was made with SDK 4.0.0 (old version)
- `originalAppUserId` wasn't properly set at that time
- Superwall won't resend old events

**You need to make a NEW test purchase** with the updated SDK.

---

## ✅ Testing Checklist

### Step 1: Rebuild & Deploy App

1. **Build the app** in Xcode (⌘B)
2. **Upload to TestFlight** (or install directly on device)
3. **Verify SDK version** is 4.10.6:
   - Check package dependencies in Xcode
   - Or add this to your app startup code temporarily:
   ```swift
   print("Superwall SDK Version: \(Superwall.shared.version ?? "unknown")")
   ```

### Step 2: Fresh Test Purchase

1. **Use a fresh test account** (or refund/reset the previous purchase)
2. **Make sure user is logged in** and identified:
   - Check console for: `✅ Superwall identified user: [uuid]`
3. **Make a NEW boost purchase**
4. **Wait 10-60 seconds** for webhook processing

### Step 3: Verify Webhook Delivery

**Check Superwall Dashboard:**
1. Go to: **Integrations → Webhooks → Tune64 Webhook → Webhook Logs**
2. Look for new entry around purchase time
3. Should show:
   - ✅ HTTP Status: `200 OK` (success)
   - ✅ Timestamp: Recent (within 1-2 minutes of purchase)

**Check Supabase Edge Function Logs:**
```bash
cd tune64
supabase functions logs superwall-webhook --limit 20
```

Look for:
```
📦 Webhook event: initial_purchase, environment: SANDBOX, productId: com.liglius.tunetown.boost.weekly
✅ Updated entitlement: user=[uuid], entitlement=boost, status=active, product=com.liglius.tunetown.boost.weekly
```

**Check Database:**
```sql
SELECT * FROM user_entitlements 
WHERE user_id = '[your-uuid]' 
ORDER BY updated_at DESC 
LIMIT 5;
```

Should show new row with:
- `entitlement`: `boost`
- `status`: `active`
- `product_id`: `com.liglius.tunetown.boost.weekly` or `.boost.monthly`
- `expires_at`: Future date

---

## 🎯 Expected Behavior

### What Should Happen:

1. **Purchase completes** in TestFlight
2. **Superwall detects transaction** (visible in Recent Events)
3. **Superwall sends webhook** (visible in Webhook Logs)
4. **Supabase receives webhook** (visible in edge function logs)
5. **Database updated** (entitlement row created/updated)
6. **Profile synced** (subscription_tier updated if applicable)

### Timeline:

- **0-10 seconds**: Transaction completes, Superwall processes
- **10-60 seconds**: Webhook sent and received
- **60+ seconds**: Database updated, app can query new entitlement

---

## 🐛 If It Still Doesn't Work

### Issue 1: Webhook Not Sent

**Symptoms:**
- Transaction visible in Recent Events
- No entry in Webhook Logs

**Possible causes:**
1. Webhook paused/disabled (check webhook status)
2. User not identified before purchase
3. Delay (wait 2-3 minutes)

### Issue 2: Webhook Sent But Failed

**Symptoms:**
- Entry in Webhook Logs shows error (400, 500, timeout)

**Check:**
1. **400 Bad Request** → Secret mismatch or missing fields
2. **500 Server Error** → Edge function error (check Supabase logs)
3. **Timeout** → Edge function too slow (shouldn't happen)

### Issue 3: Webhook Received But Database Not Updated

**Symptoms:**
- Webhook Logs show 200 OK
- Supabase logs show webhook received
- But database has no new row

**Check:**
1. Supabase logs for database errors
2. Database permissions/RLS policies
3. Product ID matches PRODUCT_MAP

---

## ✅ Success Indicators

You'll know it's working when you see:

1. ✅ **Superwall Dashboard → Webhook Logs**: Shows `200 OK` entry
2. ✅ **Supabase Edge Function Logs**: Shows `✅ Updated entitlement` message
3. ✅ **Database Query**: Shows new entitlement row
4. ✅ **App Behavior**: Boost features accessible after purchase

---

## 📝 Quick Test Steps

1. ✅ Open app (verify SDK 4.10.6 is loaded)
2. ✅ Login with test account
3. ✅ Verify identification: `✅ Superwall identified user: [uuid]`
4. ✅ Make boost purchase
5. ✅ Wait 1-2 minutes
6. ✅ Check Superwall Webhook Logs (should see new entry)
7. ✅ Check Supabase logs (should see processing)
8. ✅ Verify database has entitlement

---

## Summary

**Yes, it should work now!** ✅

The SDK update was the missing piece. With 4.10.6, `originalAppUserId` will be properly set, allowing Superwall to send webhooks with the correct user ID.

**Just remember:**
- Make a **NEW purchase** (old one won't retrigger)
- Verify user is **identified before purchase**
- Wait **1-2 minutes** for processing
- Check **webhook logs** to confirm delivery

Good luck! 🚀
