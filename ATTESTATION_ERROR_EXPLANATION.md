# Understanding Your Attestation Logs

## 🔍 What the Logs Show

Based on your logs, there are **two issues**:

### Issue 1: "appId does not match" ❌

**Error:** `{"valid":false,"error":"appId does not match"}`

**What it means:**
- The Bundle ID in your iOS app's attestation object doesn't match what the Fly.io service expects
- Service expects: `com.liglius.tunetown`
- Your app is sending: Something different (we need to find out what)

**Possible causes:**
1. **Development vs Production Bundle ID:**
   - Your app might be using a different bundle ID variant
   - Check Xcode build settings for any bundle ID overrides
   
2. **Info.plist mismatch:**
   - The actual running app has a different bundle ID than expected
   
3. **Build configuration:**
   - Different schemes might use different bundle IDs

**How to fix:**

1. **Check your actual Bundle ID:**
   ```bash
   # In Xcode, check:
   # Product → Scheme → Edit Scheme → Run → Arguments
   # Or check the built app's Info.plist
   ```

2. **Set environment variable in Fly.io:**
   ```bash
   cd attestation-server
   fly secrets set BUNDLE_IDENTIFIER="<your-actual-bundle-id>"
   fly secrets set TEAM_IDENTIFIER="9QB979GJ6G"
   fly deploy
   ```

3. **Or verify in Xcode:**
   - Open your project
   - Select TuneTown target
   - Go to "Signing & Capabilities"
   - Check "Bundle Identifier" - should be exactly `com.liglius.tunetown`

---

### Issue 2: "invalid_signature" ❌

**Error:** `Assertion verification failed: invalid_signature`

**What it means:**
- Your database has **old JWK format** keys: `{"kty":"EC","crv":"P-256",...}`
- The new service expects **PEM format**: `-----BEGIN PUBLIC KEY-----...`
- The service now **auto-converts JWK to PEM**, but there might be an issue

**Status:** ✅ **FIXED** - The Fly.io service now automatically converts JWK to PEM format

**What to do:**
1. **Try again** - The service should now handle JWK format automatically
2. **If it still fails**, force re-registration:
   ```sql
   -- Delete old JWK keys to force fresh registration with PEM format
   DELETE FROM user_device_keys WHERE public_key LIKE '{%';
   ```
3. **Then re-register** from iOS app (it will happen automatically)

---

## 🛠️ Quick Fixes

### Fix 1: Update Bundle ID in Fly.io (if different)

If your app uses a different bundle ID (e.g., `com.liglius.tunetown.dev`):

```bash
cd attestation-server
fly secrets set BUNDLE_IDENTIFIER="com.liglius.tunetown"  # or your actual bundle ID
fly deploy
```

### Fix 2: Clear Old Keys and Re-register

```sql
-- In Supabase SQL Editor
-- This will force all devices to re-register with PEM format
DELETE FROM user_device_keys;
```

Then:
- Reinstall the app (or clear UserDefaults)
- App will auto-register on next launch
- New keys will be in PEM format

### Fix 3: Verify Bundle ID in Your App

**In Xcode:**
1. Select your project in navigator
2. Select "TuneTown" target
3. Go to "General" tab
4. Check "Bundle Identifier" - should be `com.liglius.tunetown`

**Or check Info.plist:**
```bash
# The bundle ID should be in Info.plist or set via build settings
```

---

## 📊 Current Database State

Your database currently has:
- ✅ **5 device keys** stored
- ❌ **All in JWK format** (old format)
- ✅ **Service now converts JWK → PEM automatically**

---

## 🧪 Next Steps to Test

1. **Check Fly.io logs** for the actual bundle ID error:
   ```bash
   cd attestation-server
   fly logs --app tunetown-attestation | grep -i "bundle\|appId"
   ```

2. **Try device registration again** from iOS app
   - The service will now show more detailed error messages
   - Look for: `❌ [Server] BUNDLE ID MISMATCH DETECTED!`

3. **If bundle ID is wrong**, set it via environment variable:
   ```bash
   fly secrets set BUNDLE_IDENTIFIER="<actual-bundle-id>"
   ```

4. **For assertion verification**, try submitting a score again
   - The service now converts JWK to PEM automatically
   - Should work now!

---

## 🔍 Debugging Commands

**Check Fly.io service configuration:**
```bash
cd attestation-server
fly secrets list
```

**Watch logs in real-time:**
```bash
fly logs --app tunetown-attestation --follow
```

**Check database keys:**
```sql
SELECT 
  key_id,
  CASE 
    WHEN public_key LIKE '-----BEGIN%' THEN 'PEM'
    WHEN public_key LIKE '{%' THEN 'JWK'
    ELSE 'UNKNOWN'
  END as format,
  counter,
  created_at
FROM user_device_keys
ORDER BY created_at DESC;
```

---

## ✅ Expected Behavior After Fixes

1. **Device Registration:**
   - ✅ No "appId does not match" error
   - ✅ Public key stored in PEM format
   - ✅ Success message in logs

2. **Score Submission:**
   - ✅ JWK keys auto-converted to PEM
   - ✅ Signature verification succeeds
   - ✅ Counter increments

---

## 🚨 If Still Not Working

1. **Check the actual bundle ID** your app is using:
   - Add debug logging in iOS to print the bundle ID
   - Or check Xcode build settings

2. **Verify Team ID:**
   - Should be `9QB979GJ6G`
   - Check in Apple Developer Portal

3. **Check Fly.io logs** for the exact error message:
   ```bash
   fly logs --app tunetown-attestation | tail -50
   ```

The service now has better error logging, so the next attempt should show exactly what's wrong!


