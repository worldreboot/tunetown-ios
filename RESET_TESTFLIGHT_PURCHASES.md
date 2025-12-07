# How to Reset Purchases for TestFlight Users

There are several ways to reset purchases for testing. Choose the method that best fits your needs.

---

## Method 1: Delete & Recreate Sandbox Tester Account ✅ **EASIEST**

This completely resets the sandbox account's purchase history.

### Steps:

1. **Go to App Store Connect**:
   - https://appstoreconnect.apple.com
   - Navigate to **Users and Access** → **Sandbox Testers**

2. **Delete the Sandbox Tester**:
   - Find your test account (by email)
   - Click the account
   - Click **Delete** or **Remove**
   - Confirm deletion

3. **Create New Sandbox Tester** (optional):
   - Click **+** to add new sandbox tester
   - Use same email (after deletion) or different email
   - Set password
   - Save

4. **On Device**:
   - Go to **Settings** → **App Store**
   - **Sign Out** of current sandbox account
   - When making next purchase, sign in with the new/recreated account

### Result:
- ✅ All StoreKit purchase history cleared
- ✅ Superwall sees user as new (no previous purchases)
- ✅ Webhooks will treat purchases as "initial_purchase"
- ⚠️ Must wait a few minutes after deletion before recreating

---

## Method 2: Delete App & Reinstall

This clears local StoreKit transaction cache.

### Steps:

1. **Delete the app** from your device
2. **Reinstall** from TestFlight
3. **Clear Superwall state** (if needed, see Method 3)

### Result:
- ✅ Clears local StoreKit transaction cache
- ⚠️ May not clear server-side purchase history immediately
- ⚠️ Sandbox purchases persist on Apple's servers

---

## Method 3: Clear Database Entitlements (Manual Reset)

Reset only your database, not StoreKit purchases.

### Using Supabase MCP:

```sql
-- Find user by username or email
SELECT id FROM profiles WHERE username = 'test_user';

-- Delete all entitlements for that user
DELETE FROM user_entitlements WHERE user_id = '[user-uuid]';

-- Reset profile subscription tier (or let trigger do it)
UPDATE profiles 
SET subscription_tier = 'free', pro_tier_expires_at = NULL 
WHERE id = '[user-uuid]';
```

### Using Supabase Dashboard:

1. Go to **Table Editor** → `user_entitlements`
2. Filter by `user_id`
3. Delete all rows for that user

### Result:
- ✅ Database reset (entitlements cleared)
- ❌ StoreKit purchases still exist (Superwall SDK will restore them)
- ⚠️ Superwall SDK will re-sync purchases on next app launch

---

## Method 4: Use Superwall SDK Reset Method

Your app already has this functionality!

### Code Location:
`TuneTown/Services/SuperwallManager.swift`

### Method:
```swift
// Clear purchase state for current user
await SuperwallManager.shared.clearCurrentUserPurchaseState()

// Or clear for specific user ID
SuperwallManager.shared.clearPurchaseState(userId: "user-uuid")
```

### What it does:
- ✅ Resets Superwall SDK's local state
- ✅ Clears subscription status in SDK
- ⚠️ **Does NOT clear StoreKit transactions** (those persist)
- ⚠️ StoreKit will re-sync purchases when app restarts

### Usage:
Add this to your settings or testing menu for easy access during testing.

---

## Method 5: Use StoreKit Configuration File (Development Only)

For local development (doesn't work with webhooks, but useful for UI testing).

### Steps:

1. **Create StoreKit Configuration File** in Xcode:
   - File → New → File → StoreKit Configuration File
   - Add your products
   - Mark all as "not purchased"

2. **Use for Testing**:
   - Product → Scheme → Edit Scheme
   - Run → Options → StoreKit Configuration
   - Select your configuration file

3. **Reset**:
   - In Xcode, Product → Run (this resets local state)
   - Or manually edit the `.storekit` file

### Result:
- ✅ Resets local purchase state instantly
- ❌ **Does NOT work with webhooks** (no server notifications)
- ✅ Good for UI/paywall testing only

---

## Method 6: Complete Reset (All of the Above)

For a completely clean slate:

### Steps:

1. **Delete Sandbox Tester** (Method 1)
2. **Clear Database Entitlements** (Method 3)
3. **Delete & Reinstall App** (Method 2)
4. **Clear Superwall State** (Method 4)

### Result:
- ✅ Complete reset on all fronts
- ✅ Fresh start for testing

---

## Recommended Approach for Testing

### For Webhook Testing:

**Use Method 1 (Delete Sandbox Tester)** because:
- ✅ Most reliable for webhook testing
- ✅ Ensures "initial_purchase" events
- ✅ Clears all server-side state
- ✅ No leftover purchases interfering

### For Quick UI Testing:

**Use Method 4 (Superwall SDK Reset)** because:
- ✅ Fast and easy
- ✅ Can be triggered in-app
- ✅ Good for rapid iteration

### For Complete Reset:

**Use Method 6 (All Methods)** when:
- ✅ Testing full purchase flow
- ✅ Want to simulate new user experience
- ✅ Need completely clean state

---

## How to Verify Reset

### Check Database:
```sql
SELECT * FROM user_entitlements WHERE user_id = '[user-uuid]';
-- Should return no rows

SELECT subscription_tier FROM profiles WHERE id = '[user-uuid]';
-- Should be 'free'
```

### Check Superwall Dashboard:
1. Go to **Revenue** → **Transactions**
2. Filter by sandbox tester email
3. Should see no transactions (if sandbox account was deleted)

### Check App:
- Paywalls should appear when accessing premium features
- `Superwall.shared.subscriptionStatus` should be `.inactive`

---

## Important Notes

### StoreKit Transaction Persistence:

⚠️ **StoreKit transactions persist** even after:
- Deleting app
- Clearing Superwall state
- Clearing database

**Only these clear StoreKit transactions:**
- ✅ Deleting sandbox tester account
- ✅ Waiting for subscription to expire (takes time)

### Sandbox Account Limitations:

- ⚠️ Can only have **up to 3,000 sandbox testers** per app
- ⚠️ Deleted accounts can be **recreated after a few minutes**
- ⚠️ Each sandbox tester is **per app** (not per Apple ID)

### Production Purchases:

- ❌ **CANNOT be reset** (real money transactions)
- ❌ Must use refund process through App Store Connect
- ⚠️ Only works for sandbox/test accounts

---

## Quick Reference Commands

### Reset via Database (Supabase):
```sql
-- Complete reset for a user
DELETE FROM user_entitlements WHERE user_id = '[uuid]';
UPDATE profiles SET subscription_tier = 'free', pro_tier_expires_at = NULL WHERE id = '[uuid]';
```

### Reset via App Code:
```swift
// In your app
await SuperwallManager.shared.clearCurrentUserPurchaseState()
```

### Reset via App Store Connect:
1. Users and Access → Sandbox Testers
2. Delete test account
3. Recreate if needed

---

## Troubleshooting

### "Purchases keep coming back"

**Cause**: StoreKit is re-syncing from Apple's servers

**Solution**: Delete sandbox tester account (Method 1)

### "Can't delete sandbox tester"

**Cause**: Account might be in use

**Solution**: 
- Wait a few minutes
- Try from different browser/device
- Check if account is currently signed in on device

### "Webhook still shows old purchase"

**Cause**: Webhook was already sent (can't be undone)

**Solution**: 
- Make new purchase with reset account
- Old webhook data remains in logs (can't delete)

---

## Summary

**Best Method for TestFlight Webhook Testing:**
→ **Method 1: Delete & Recreate Sandbox Tester Account**

**Best Method for Quick App Testing:**
→ **Method 4: Use Superwall SDK Reset (in-app)**

**Best Method for Complete Reset:**
→ **Method 6: Combine all methods**
