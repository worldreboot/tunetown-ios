# Superwall Webhook & Paywall Testing Plan

## Overview

This document provides a concrete, step-by-step testing plan for validating the Superwall webhook integration and paywall functionality in TuneTown.

## ✅ Verified: TestFlight Builds Trigger Webhooks

**YES, TestFlight builds WILL trigger Superwall webhooks.**

### How It Works:
- **TestFlight with Sandbox Apple ID**: Purchases made in TestFlight builds using sandbox test accounts will trigger App Store Server Notifications, which Superwall processes and sends to your webhook endpoint.
- **Environment Field**: Webhook events from TestFlight sandbox purchases will have `environment: "SANDBOX"` in the payload.
- **Your Webhook Code**: Currently configured to process SANDBOX events (filter is commented out in the edge function), so TestFlight purchases will be processed normally.

### Important Notes:
- ✅ **TestFlight builds trigger webhooks** - Use TestFlight with sandbox Apple ID for webhook testing
- ❌ **Local StoreKit testing does NOT trigger webhooks** - StoreKit Configuration files and StoreKitTest in Xcode do not generate App Store Server Notifications, so webhooks won't fire
- ⚠️ **Production sandbox**: TestFlight uses the production sandbox environment, so transactions appear as sandbox but go through Apple's real sandbox servers

### Testing Recommendation:
Use TestFlight builds for comprehensive webhook testing before going to production. This is the recommended approach per Superwall documentation.

---

## Pre-Testing Checklist

### 1. Environment Setup Verification

- [ ] **Supabase Edge Function Deployed**
  ```bash
  cd tune64
  supabase functions list
  # Verify: superwall-webhook function exists and is deployed
  ```

- [ ] **Supabase Secrets Configured**
  - Check Supabase Dashboard → Project Settings → Edge Functions → Secrets:
    - [ ] `SUPERWALL_WEBHOOK_SECRET` is set
    - [ ] `SUPABASE_URL` is set
    - [ ] `SUPABASE_SERVICE_ROLE_KEY` is set

- [ ] **Superwall Dashboard Configuration**
  - [ ] Webhook URL is configured: `https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook`
  - [ ] Webhook signing secret matches `SUPERWALL_WEBHOOK_SECRET`
  - [ ] All events are enabled in webhook settings
  - [ ] Placements configured:
    - [ ] `campaign_trigger`
    - [ ] `trade_trigger`
    - [ ] `boost_trigger`
    - [ ] `dailyLimitUpgrade`

- [ ] **Product IDs Verified**
  Verify these match between App Store Connect and the webhook function:
  - [ ] `com.liglius.tunetown.lifetime` (Pro - Lifetime)
  - [ ] `com.liglius.tunetown.pro.monthly` (Pro - Monthly)
  - [ ] `com.liglius.tunetown.pro.yearly` (Pro - Yearly)
  - [ ] `com.liglius.tunetown.boost.weekly` (Boost - Weekly)
  - [ ] `com.liglius.tunetown.boost.monthly` (Boost - Monthly)

- [ ] **Database Schema**
  - [ ] `user_entitlements` table exists
  - [ ] `user_current_access` view exists
  - [ ] Trigger `sync_subscription_tier_trigger` is active
  - [ ] RLS policies are configured

---

## Part 1: User Identification Testing

### Test 1.1: Verify User Identification on Login

**Purpose**: Ensure Superwall SDK correctly identifies users with Supabase UUID.

**Steps**:
1. Build and run the iOS app
2. Log in with a test account
3. Check Xcode console logs for:
   ```
   ✅ Superwall identified user: [uuid-here]
   ```

**Expected Result**:
- Log appears immediately after successful login
- UUID matches the Supabase `auth.users.id` for the logged-in user
- No errors in console

**Verification**:
```swift
// Check Supabase
SELECT id FROM auth.users WHERE email = 'test@example.com';
// Compare with console log UUID
```

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 1.2: Verify User ID Persistence

**Purpose**: Ensure user identification persists across app restarts.

**Steps**:
1. Log in to the app
2. Verify Superwall identification log appears
3. Force quit the app
4. Reopen the app (don't log out)
5. Check console for identification log again

**Expected Result**:
- User should be automatically re-identified on app launch
- Same UUID should be used

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Part 2: Paywall Presentation Testing

### Test 2.1: Campaign Trigger Paywall

**Purpose**: Test paywall presentation for campaign/crate features.

**Location**: `CrateDetailsView.swift` (line 471)

**Steps**:
1. Log in as a free user
2. Navigate to a crate details screen
3. Attempt to use a premium feature (e.g., open crate without watching ad)
4. Observe paywall behavior

**Expected Result**:
- Paywall appears with placement `campaign_trigger`
- Paywall shows correct products (Pro subscriptions)
- Console log: `🎯 Force presenting paywall for placement: campaign_trigger`
- Console log: `✅ Paywall register() completed for placement: campaign_trigger`

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 2.2: Trade Trigger Paywall

**Purpose**: Test paywall for trade-related features.

**Locations**: `TradeView.swift`, `InboxView.swift`

**Steps**:
1. Log in as a free user
2. Navigate to Trade screen
3. Attempt to create a trade or accept a trade offer
4. Observe paywall behavior

**Expected Result**:
- Paywall appears with placement `trade_trigger`
- Multiple trigger points work (create trade, accept trade, etc.)
- Console shows appropriate logs

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 2.3: Boost Trigger Paywall

**Purpose**: Test boost paywall presentation.

**Location**: `HomeView.swift` (line 130)

**Steps**:
1. Log in as a free or pro user (without boost)
2. Navigate to Home screen
3. Trigger boost feature (e.g., spin wheel, daily reward)
4. Observe paywall

**Expected Result**:
- Paywall appears with placement `boost_trigger`
- Shows Boost subscription options (weekly, monthly)
- Console logs present

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 2.4: Daily Limit Upgrade Paywall

**Purpose**: Test paywall for daily limit features.

**Location**: `CrateDetailsView.swift` (line 1446)

**Steps**:
1. Log in as a free user
2. Use a feature that has daily limits
3. Reach the daily limit
4. Attempt to use feature again

**Expected Result**:
- Paywall appears with placement `dailyLimitUpgrade`
- Appropriate products shown

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 2.5: Paywall Dismissal

**Purpose**: Verify paywall can be dismissed without purchase.

**Steps**:
1. Trigger any paywall
2. Tap "Close" or swipe down to dismiss
3. Verify app continues normally

**Expected Result**:
- Paywall dismisses smoothly
- No app crashes
- User remains on the same screen
- Feature access remains restricted

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Part 3: Webhook Testing (Sandbox Environment)

### Test 3.1: Initial Purchase - Pro Monthly

**Purpose**: Test webhook receives and processes initial purchase event.

**Prerequisites**:
- **TestFlight build installed** (recommended - see overview section)
- OR Development build with sandbox testing enabled
- Test user is logged in and identified
- Sandbox test account set up in App Store Connect
- Sandbox testing enabled in iOS settings (Settings → App Store → Sandbox Account)

**⚠️ Important**: 
- **TestFlight builds WILL trigger webhooks** ✅
- **Local StoreKit testing will NOT trigger webhooks** ❌
- For best results, use a TestFlight build for webhook testing

**Steps**:
1. Install TestFlight build on device
2. Log in as test user (note the UUID)
3. Trigger paywall (e.g., `trade_trigger`)
4. Purchase Pro Monthly subscription using sandbox account
5. Complete purchase flow
6. Wait 10-30 seconds for webhook to process

**Verification Steps**:
```sql
-- Check user_entitlements table
SELECT * FROM user_entitlements 
WHERE user_id = '[test-user-uuid]'
ORDER BY created_at DESC;

-- Expected result:
-- user_id | entitlement | status  | product_id                      | expires_at
-- --------|-------------|---------|----------------------------------|------------
-- [uuid]  | pro         | active  | com.liglius.tunetown.pro.monthly | [future date]
```

```sql
-- Check profiles table sync
SELECT id, subscription_tier, pro_tier_expires_at 
FROM profiles 
WHERE id = '[test-user-uuid]';

-- Expected result:
-- subscription_tier: 'pro'
-- pro_tier_expires_at: [future date matching expires_at above]
```

**Check Edge Function Logs**:
```bash
cd tune64
supabase functions logs superwall-webhook --tail
```

Look for:
```
📦 Webhook event: initial_purchase, environment: SANDBOX, productId: com.liglius.tunetown.pro.monthly
✅ Updated entitlement: user=[uuid], entitlement=pro, status=active, product=com.liglius.tunetown.pro.monthly
```

**Note**: The `environment: SANDBOX` field confirms this is a test purchase. Your webhook is currently configured to process SANDBOX events (filter is commented out), which is correct for testing.

**Check Superwall Dashboard**:
- Go to Superwall Dashboard → Webhooks → Logs
- Verify webhook was sent and received 200 response

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 3.2: Initial Purchase - Pro Lifetime

**Purpose**: Test lifetime purchase webhook processing.

**Steps**:
1. Use a fresh test account (or reset purchases)
2. Purchase Pro Lifetime subscription
3. Wait for webhook processing

**Verification**:
```sql
SELECT * FROM user_entitlements 
WHERE user_id = '[test-user-uuid]' 
AND product_id = 'com.liglius.tunetown.lifetime';
```

**Expected Result**:
- `status`: `active`
- `expires_at`: `NULL` (lifetime purchases don't expire)
- `entitlement`: `pro`

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 3.3: Initial Purchase - Boost Weekly

**Purpose**: Test boost subscription webhook processing.

**Steps**:
1. Purchase Boost Weekly subscription
2. Wait for webhook processing

**Verification**:
```sql
SELECT * FROM user_entitlements 
WHERE user_id = '[test-user-uuid]' 
AND entitlement = 'boost';
```

**Expected Result**:
- `status`: `active`
- `expires_at`: Date ~7 days in future
- `product_id`: `com.liglius.tunetown.boost.weekly`

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 3.4: Subscription Renewal

**Purpose**: Test webhook processes renewal events correctly.

**Prerequisites**: User has active monthly subscription

**Steps**:
1. Wait for subscription to renew (or simulate renewal in Superwall dashboard)
2. Monitor webhook logs

**Verification**:
```sql
-- Check expires_at was updated
SELECT * FROM user_entitlements 
WHERE user_id = '[test-user-uuid]' 
AND entitlement = 'pro'
ORDER BY updated_at DESC;
```

**Expected Result**:
- Status remains `active`
- `expires_at` is extended by subscription period
- `updated_at` timestamp reflects renewal time

**Edge Function Log**:
```
📦 Webhook event: renewal, environment: SANDBOX, productId: com.liglius.tunetown.pro.monthly
✅ Updated entitlement: user=[uuid], entitlement=pro, status=active, product=com.liglius.tunetown.pro.monthly
```

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 3.5: Subscription Cancellation

**Purpose**: Test cancellation event processing.

**Steps**:
1. Cancel subscription via Superwall dashboard or App Store
2. Wait for webhook event

**Verification**:
```sql
SELECT * FROM user_entitlements 
WHERE user_id = '[test-user-uuid]' 
AND entitlement = 'pro';
```

**Expected Result**:
- `status`: `cancelled`
- `expires_at`: Remains set to original expiration date
- Subscription continues until expiration

**Edge Function Log**:
```
📦 Webhook event: cancellation, environment: SANDBOX, productId: com.liglius.tunetown.pro.monthly
✅ Updated entitlement: user=[uuid], entitlement=pro, status=cancelled
```

**Note**: User should still have access until `expires_at` date.

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 3.6: Subscription Expiration

**Purpose**: Test expiration event processing.

**Prerequisites**: Subscription has expired or cancelled subscription reached expiration

**Steps**:
1. Wait for subscription to expire (or simulate in Superwall dashboard)
2. Monitor webhook

**Verification**:
```sql
SELECT * FROM user_entitlements 
WHERE user_id = '[test-user-uuid]' 
AND entitlement = 'pro';
```

**Expected Result**:
- `status`: `expired`
- User should no longer have pro access

**Check profiles sync**:
```sql
SELECT subscription_tier FROM profiles WHERE id = '[test-user-uuid]';
-- Expected: 'free'
```

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 3.7: Uncancellation

**Purpose**: Test when user re-subscribes after cancellation.

**Steps**:
1. User has cancelled subscription (but still active until expiration)
2. User re-subscribes before expiration
3. Monitor webhook

**Verification**:
```sql
SELECT * FROM user_entitlements 
WHERE user_id = '[test-user-uuid]' 
AND entitlement = 'pro';
```

**Expected Result**:
- `status`: Changes from `cancelled` to `active`
- `expires_at` extended

**Edge Function Log**:
```
📦 Webhook event: uncancellation, environment: SANDBOX
✅ Updated entitlement: user=[uuid], entitlement=pro, status=active
```

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 3.8: Multiple Entitlements (Pro + Boost)

**Purpose**: Test user can have both pro and boost simultaneously.

**Steps**:
1. User has active Pro subscription
2. User purchases Boost subscription
3. Verify both entitlements exist

**Verification**:
```sql
SELECT * FROM user_entitlements 
WHERE user_id = '[test-user-uuid]'
ORDER BY entitlement;
```

**Expected Result**:
- Two rows: one for `pro` (active) and one for `boost` (active)
- Both have correct `product_id` and `expires_at`

**Check view**:
```sql
SELECT * FROM user_current_access 
WHERE user_id = '[test-user-uuid]';
```

**Expected Result**:
- `is_pro`: `true`
- `boost_expires_at`: Future date

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Part 4: Entitlement Service Testing

### Test 4.1: hasProAccess() - Active User

**Purpose**: Test EntitlementService correctly identifies pro users.

**Steps**:
1. User has active Pro subscription (from Test 3.1)
2. In app, check pro access programmatically:

```swift
let hasPro = try await EntitlementService.shared.hasProAccess()
print("User has pro: \(hasPro)")
```

**Expected Result**:
- Returns `true`
- No errors thrown

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 4.2: hasProAccess() - Free User

**Purpose**: Test EntitlementService correctly identifies free users.

**Steps**:
1. User has no active subscription
2. Check pro access:

```swift
let hasPro = try await EntitlementService.shared.hasProAccess()
```

**Expected Result**:
- Returns `false`

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 4.3: hasActiveBoost() - Active Boost

**Purpose**: Test boost detection with active subscription.

**Steps**:
1. User has active Boost subscription
2. Check boost access:

```swift
let hasBoost = try await EntitlementService.shared.hasActiveBoost()
```

**Expected Result**:
- Returns `true`
- Works correctly even if `boost_expires_at` is in the future

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 4.4: hasActiveBoost() - Expired Boost

**Purpose**: Test boost detection with expired subscription.

**Steps**:
1. User had boost that has expired
2. Check boost access:

```swift
let hasBoost = try await EntitlementService.shared.hasActiveBoost()
```

**Expected Result**:
- Returns `false` (even if row exists with `status: expired`)

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 4.5: getAccessStatus() - Full Status

**Purpose**: Test getting complete access status.

**Steps**:
```swift
let access = try await EntitlementService.shared.getAccessStatus()
print("Pro: \(access?.isPro ?? false)")
print("Boost expires: \(access?.boostExpiresAt ?? "none")")
```

**Expected Result**:
- Returns `UserCurrentAccess` object
- `isPro` reflects current pro status
- `boostExpiresAt` shows expiration date or nil

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Part 5: App Behavior Testing

### Test 5.1: Feature Access After Purchase

**Purpose**: Verify pro features unlock immediately after purchase.

**Steps**:
1. Start as free user
2. Attempt pro feature (should show paywall)
3. Purchase Pro subscription
4. Wait for webhook processing (10-30 seconds)
5. Attempt same pro feature again

**Expected Result**:
- Pro feature is now accessible
- Paywall does not appear
- User experience is smooth

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 5.2: Paywall Suppression for Pro Users

**Purpose**: Verify paywalls don't show for users with active subscriptions.

**Steps**:
1. User has active Pro subscription
2. Navigate to screens with paywall triggers
3. Attempt premium features

**Expected Result**:
- Paywalls do not appear
- Features are accessible directly
- Console may show: `📊 Current subscription status: active`

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 5.3: Subscription Status After App Restart

**Purpose**: Verify subscription status persists correctly.

**Steps**:
1. User has active Pro subscription
2. Force quit app
3. Reopen app
4. Check if pro features are still accessible

**Expected Result**:
- Superwall SDK syncs subscription status on launch
- Pro features remain accessible
- No need to repurchase

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 5.4: Expired Subscription Handling

**Purpose**: Test app behavior when subscription expires.

**Steps**:
1. User has subscription that expires
2. Wait for expiration (or simulate in Superwall dashboard)
3. Wait for webhook to process
4. Restart app or navigate to pro feature

**Expected Result**:
- Pro features become inaccessible
- Paywalls appear when attempting pro features
- `EntitlementService.hasProAccess()` returns false

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Part 6: Webhook Security & Error Handling

### Test 6.1: Invalid Signature Rejection

**Purpose**: Verify webhook rejects requests with invalid signatures.

**Steps**:
1. Make manual POST request to webhook endpoint with invalid signature:

```bash
curl -X POST https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook \
  -H "svix-id: test-id" \
  -H "svix-timestamp: 1234567890" \
  -H "svix-signature: invalid-signature" \
  -d '{"test": "data"}'
```

**Expected Result**:
- Returns `400 Bad Request`
- Response: "Invalid signature"
- Edge function logs show: "Webhook verification failed"
- No database changes made

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 6.2: Missing Required Fields

**Purpose**: Test webhook handles missing data gracefully.

**Note**: This is difficult to test with real Superwall webhooks, but verify error handling in code.

**Expected Behavior**:
- Missing `productId`: Returns 400, logs error
- Missing `originalAppUserId`: Returns 400, logs error
- Invalid UUID format: Returns 400, logs error
- Unknown productId: Returns 200, logs warning (ignores gracefully)

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 6.3: Unknown Product Handling

**Purpose**: Verify webhook handles unknown products gracefully.

**Note**: Add a test product ID to Superwall that's not in PRODUCT_MAP.

**Expected Result**:
- Webhook receives event
- Returns 200 OK
- Logs: "Unknown productId: [product-id]"
- No database changes
- Does not crash or error

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Part 7: Edge Cases & Stress Testing

### Test 7.1: Rapid Purchase/Refund Cycle

**Purpose**: Test webhook handles rapid state changes.

**Steps**:
1. Purchase subscription
2. Immediately request refund (via App Store Connect)
3. Monitor webhook events

**Expected Result**:
- Webhook processes both purchase and refund events
- Database reflects final state correctly
- No race conditions or duplicate entries

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 7.2: Simultaneous Entitlement Updates

**Purpose**: Test webhook handles concurrent requests.

**Steps**:
1. Have two devices with same account
2. Purchase on device 1
3. Purchase boost on device 2 (almost simultaneously)
4. Monitor webhook processing

**Expected Result**:
- Both webhooks process successfully
- Both entitlements are recorded
- No data corruption or conflicts

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 7.3: User Deletion

**Purpose**: Test behavior when user account is deleted.

**Steps**:
1. User has active subscription
2. Delete user account from Supabase
3. Check if `user_entitlements` are cascade deleted

**Verification**:
```sql
SELECT * FROM user_entitlements WHERE user_id = '[deleted-user-uuid]';
-- Should return no rows (cascade delete)
```

**Expected Result**:
- Entitlements are deleted due to `on delete cascade`
- No orphaned records

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Part 8: Monitoring & Logging

### Test 8.1: Edge Function Logging

**Purpose**: Verify comprehensive logging for debugging.

**Check Logs**:
```bash
cd tune64
supabase functions logs superwall-webhook --limit 100
```

**Expected Logs Include**:
- ✅ Event received: `📦 Webhook event: [event-name]`
- ✅ Environment: `environment: SANDBOX` or `PRODUCTION`
- ✅ Success: `✅ Updated entitlement: user=[uuid], entitlement=[type], status=[status]`
- ❌ Errors: Detailed error messages if failures occur

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 8.2: Superwall Dashboard Webhook Logs

**Purpose**: Verify webhooks are being sent by Superwall.

**Steps**:
1. Go to Superwall Dashboard → Integrations → Webhooks
2. Click on your webhook
3. Review webhook logs

**Expected**:
- Recent events show in logs
- Response status: `200 OK`
- Response time is reasonable (< 2 seconds)

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Part 9: Production Readiness

### Test 9.1: Switch to Production Environment

**Purpose**: Verify webhook handles production events.

**Prerequisites**:
- App is in production (App Store release)
- Production webhook URL is configured in Superwall
- Real purchase with production Apple ID (not sandbox)

**Steps**:
1. Make real purchase from production App Store build (not TestFlight)
2. Monitor webhook logs for `environment: PRODUCTION`
3. Verify processing is correct

**Important Notes**:
- **TestFlight purchases are SANDBOX**: Even TestFlight builds send `environment: SANDBOX` events
- **Production purchases only from App Store**: Only purchases from the actual App Store release will have `environment: PRODUCTION`
- **Your webhook processes both**: Currently configured to process both SANDBOX and PRODUCTION events (filter is commented out)
- **Optional**: For production, you may want to uncomment the SANDBOX filter if you only want to process real purchases

**Check Environment Handling**:
```typescript
// In your edge function, line 98-101:
// Currently commented out - processes both SANDBOX and PRODUCTION
// Uncomment if you want to ignore sandbox events in production:
// if (environment === "SANDBOX") {
//   console.log("Ignoring sandbox event");
//   return new Response("Ignoring sandbox event", { status: 200 });
// }
```

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

### Test 9.2: Performance Testing

**Purpose**: Verify webhook responds quickly.

**Expected Metrics**:
- Webhook response time: < 500ms
- Database update time: < 100ms
- Total end-to-end (purchase → database update): < 5 seconds

**Status**: [ ] Pass / [ ] Fail
**Notes**: _________________________________

---

## Quick Test Checklist

For a quick smoke test, verify these critical flows:

- [ ] **User Identification**: User is identified with UUID after login
- [ ] **Paywall Display**: Paywall appears when triggering premium feature
- [ ] **Purchase Flow**: Can complete purchase through paywall
- [ ] **Webhook Receives Event**: Check edge function logs within 30 seconds
- [ ] **Database Updated**: `user_entitlements` table has new row
- [ ] **Access Granted**: Pro feature is accessible after purchase
- [ ] **Status Persists**: Subscription status persists after app restart

---

## Troubleshooting Guide

### Issue: Webhook not receiving events

**Check**:
1. Superwall Dashboard → Webhooks → Verify URL is correct
2. Supabase Edge Function → Verify function is deployed
3. Network connectivity → Can Superwall reach your endpoint?
4. Logs → Check both Superwall and Supabase logs

**Solution**: Verify webhook URL and signing secret match exactly.

---

### Issue: Entitlements not updating in database

**Check**:
1. Edge function logs for errors
2. Database RLS policies allow service role access
3. User UUID matches between Superwall and Supabase
4. Product IDs match exactly (case-sensitive)

**Solution**: Check logs, verify user identification, confirm product IDs.

---

### Issue: Paywall not appearing

**Check**:
1. Superwall SDK is initialized correctly
2. API key is set in Info.plist
3. Placement name matches dashboard exactly
4. Placement is configured for "All Users" (for forcePresentPaywall)

**Solution**: Verify Superwall configuration, check placement names.

---

### Issue: User has subscription but features locked

**Check**:
1. `user_entitlements` table has active row
2. `EntitlementService.hasProAccess()` returns true
3. Superwall SDK subscription status
4. App logic checking entitlements correctly

**Solution**: Verify database state, check app logic flow.

---

## Test Results Summary

**Test Date**: _______________
**Tester**: _______________
**Environment**: [ ] Sandbox / [ ] Production / [ ] Both

**Overall Status**: [ ] ✅ Pass / [ ] ⚠️ Partial / [ ] ❌ Fail

**Critical Issues Found**: _______________

**Notes**: _______________

---

## Next Steps After Testing

1. [ ] Document any issues found
2. [ ] Fix critical bugs
3. [ ] Re-test failed scenarios
4. [ ] Update documentation with learnings
5. [ ] Set up monitoring/alerts for webhook failures
6. [ ] Prepare for production rollout
