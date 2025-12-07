# Why Superwall Detected Transaction But Didn't Send Webhook

## Root Cause

**Superwall requires `originalAppUserId` to be set BEFORE purchase** to send webhooks. If the user wasn't identified before the purchase, Superwall will:
- ✅ Detect and record the transaction (what you see in Recent Events)
- ❌ NOT send a webhook (because it doesn't know which user ID to include)

---

## Critical Issue: User Identification Timing

### The Problem

Your code shows user identification happens:
- In `ContentView.swift` (after session check)
- In `SplashScreen.swift` (after Apple Sign In)

**BUT**: If the user was already logged in from a previous session, and the app was restarted, the identification might not happen at the right time.

### How to Check

**In Xcode Console, look for this log BEFORE your purchase timestamp (8:02:19 PM):**
```
✅ Superwall identified user: [your-uuid]
```

**If this log is MISSING or appears AFTER the purchase:**
- ❌ That's the problem
- Superwall doesn't know the user ID
- Webhook won't be sent

---

## Solution Steps

### Step 1: Verify User Identification Happened

Check Xcode console logs around your purchase time (8:02-8:03 PM):

1. **Was the user identified BEFORE purchase?**
   - Look for: `✅ Superwall identified user: [uuid]`
   - Must appear BEFORE: `8:02:19 PM - Paywall Open`

2. **Check app launch sequence:**
   - When did the app start?
   - Was there a `Session Start` event?
   - Was user identification called?

---

### Step 2: Check Superwall Dashboard Webhook Configuration

**Go to**: Superwall Dashboard → Integrations → Webhooks

**Verify**:
1. **Webhook exists and is enabled**
   - Status should show "Active" or "Enabled"
   - URL should be: `https://tpytbblqqibzpxdhkyat.supabase.co/functions/v1/superwall-webhook`

2. **Events are enabled**
   - ✅ **Initial Purchase** - MUST be enabled
   - ✅ Renewal
   - ✅ Other events...

3. **Check "Webhook Logs" tab**
   - Are there ANY webhook attempts?
   - Even failed ones would show here
   - If completely empty, webhook wasn't triggered at all

---

### Step 3: Force User Identification Before Purchase

**Update your code to ensure user is ALWAYS identified before any purchase can happen:**

#### Option A: Identify in App Startup (Recommended)

In `TuneTownApp.swift` or `ContentView.swift`, ensure identification happens on every app launch:

```swift
// In ContentView.swift, checkSession() function
private func checkSession() async {
    do {
        let session = try await SupabaseManager.client.auth.session
        isAuthenticated = true
        
        // ✅ Identify user IMMEDIATELY after session check
        let userId = session.user.id.uuidString
        SuperwallManager.shared.identifyUser(supabaseUserId: userId)
        print("✅ [ContentView] Superwall user identified: \(userId)")
        
        // ... rest of your code
    }
}
```

#### Option B: Identify Before Paywall Presentation

In `SuperwallManager.swift`, add identification check before presenting paywall:

```swift
func presentPaywall(placement: String, completion: @escaping () -> Void) {
    // Ensure user is identified before showing paywall
    Task {
        if let user = try? await SupabaseManager.client.auth.session.user {
            let userId = user.id.uuidString
            Superwall.shared.identify(userId: userId)
            print("✅ [SuperwallManager] User identified before paywall: \(userId)")
        }
    }
    
    Superwall.shared.register(placement: placement) {
        completion()
    }
}
```

---

### Step 4: Verify Webhook Configuration in Dashboard

**Double-check these settings:**

1. **Go to**: Superwall Dashboard → Integrations → Webhooks
2. **Click your webhook**
3. **Verify**:
   - ✅ Status: **Active/Enabled**
   - ✅ URL: Correct Supabase URL
   - ✅ **"Initial Purchase" event is CHECKED** ✅
   - ✅ Signing secret is set (matches Supabase secret)

---

### Step 5: Test Sequence

**Correct test sequence:**

1. ✅ Launch app
2. ✅ Check console for: `✅ Superwall identified user: [uuid]`
3. ✅ Wait for identification log
4. ✅ THEN trigger paywall
5. ✅ Make purchase
6. ✅ Check Superwall Dashboard → Webhooks → Logs for webhook attempt

---

## Why This Happens

According to Superwall documentation:

> The `originalAppUserId` field is present in webhook events if:
> - The user ID was sent to stores on-device via StoreKit
> - User IDs are in UUIDv4 format
> - **The user was identified BEFORE the purchase**

**If `originalAppUserId` is missing, Superwall cannot send a webhook** because it doesn't know which user the purchase belongs to.

---

## Immediate Action Items

### 1. Check Console Logs NOW

Look at your Xcode console from around 8:02 PM:

```
✅ Superwall identified user: [uuid]  ← MUST appear BEFORE purchase
```

If this is missing, that's your problem.

### 2. Check Superwall Dashboard

- Go to: Integrations → Webhooks → Your Webhook → Webhook Logs
- Are there ANY log entries? (even failed ones)
- If completely empty = webhook not triggered (likely missing user ID)

### 3. Fix User Identification

Ensure identification happens:
- On app launch (even if session already exists)
- Before any paywall is shown
- Before any purchase can happen

### 4. Test Again

After fixing identification:
1. Restart app
2. Verify identification log appears
3. Make test purchase
4. Check webhook logs within 1-2 minutes

---

## Additional Checks

### Check Superwall SDK Version

Superwall requires SDK 4.5.2+ for reliable webhook support. Check your `project.yml`:

```yaml
packages:
  superwall-ios:
    url: https://github.com/superwall/Superwall-iOS
    version: [check version]
```

### Check UUID Format

Your user IDs should be UUIDv4 format. Verify in console logs:
- Format: `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`
- Your Supabase user IDs should already be in this format

---

## Summary

**Most Likely Cause**: User wasn't identified before purchase, so Superwall doesn't have `originalAppUserId` to include in the webhook, and therefore doesn't send it.

**Fix**: Ensure `SuperwallManager.shared.identifyUser()` is called:
1. ✅ On every app launch (after session check)
2. ✅ Before paywall presentation
3. ✅ Before any purchase can occur

**Verify**: Check Xcode console logs to confirm identification happened BEFORE the purchase timestamp.
