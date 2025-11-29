# Quick Start: Testing Attestation Flow

## ✅ Prerequisites Check

1. **Fly.io Service:** ✅ Running at `https://tunetown-attestation.fly.dev/`
2. **Supabase Functions:** ✅ Deployed (`register-device` and `rhythm-game-submit-run`)
3. **iOS App:** Ready to test on a **real device** (not simulator)

---

## 🧪 Step-by-Step Testing

### Test 1: Device Registration (First Time)

**What happens:**
- App launches → User logs in → `ContentView.checkSession()` calls `registerDevice()`
- iOS generates key → Gets challenge → Creates attestation → Sends to Supabase
- Supabase delegates to Fly.io → Fly.io verifies → Supabase stores public key

**How to test:**

1. **On a REAL iOS device** (not simulator):
   ```bash
   # Clear any existing registration (optional - to force fresh registration)
   # In Xcode: Product → Scheme → Edit Scheme → Run → Arguments
   # Add: -FIRDebugEnabled YES
   # Or just delete and reinstall the app
   ```

2. **Launch the app and log in**

3. **Watch the logs:**
   
   **iOS Console (Xcode):**
   - Look for: `🔐 [AttestationService] Starting device registration`
   - Look for: `✅ [AttestationService] Device registered successfully`
   
   **Supabase Dashboard:**
   - Go to: Edge Functions → `register-device` → Logs
   - Look for: `🔐 [register-device] Processing registration`
   - Look for: `✅ [register-device] Device registered successfully`
   
   **Fly.io Logs:**
   ```bash
   cd attestation-server
   fly logs --app tunetown-attestation
   ```
   - Look for: `🔐 [Server] Verifying attestation...`
   - Look for: `✅ [Server] Attestation valid`

4. **Verify in Database:**
   ```sql
   -- Run in Supabase SQL Editor
   SELECT 
     user_id,
     key_id,
     LEFT(public_key, 80) as public_key_preview,
     counter,
     created_at
   FROM user_device_keys
   ORDER BY created_at DESC
   LIMIT 1;
   ```
   
   **Expected:**
   - New row with your user_id
   - `public_key` starts with `-----BEGIN PUBLIC KEY-----`
   - `counter` is `0`

---

### Test 2: Score Submission with Attestation

**What happens:**
- User plays rhythm game → Submits score
- iOS signs request body → Sends assertion + key_id in headers
- Supabase verifies assertion via Fly.io → Updates counter → Processes score

**How to test:**

1. **Play a rhythm game** in your iOS app

2. **Complete a song** and submit your score

3. **Watch the logs:**

   **iOS Console:**
   - Look for: `🔐 [AttestationService] Requesting signature from Apple Secure Enclave...`
   - Look for: `✅ [AttestationService] Received signature from Apple`
   - Look for: `✅ [RhythmGameService] Score submitted successfully with App Attestation`
   
   **Supabase Dashboard:**
   - Go to: Edge Functions → `rhythm-game-submit-run` → Logs
   - Look for: `🔐 [rhythm-game-submit-run] Received Key ID`
   - Look for: `🔐 [verifyAssertion] Delegating to external service`
   - Look for: `✅ [verifyAssertion] Success! New counter: X`
   
   **Fly.io Logs:**
   ```bash
   fly logs --app tunetown-attestation | grep -i assertion
   ```
   - Look for: `🔐 [Server] Verifying assertion...`
   - Look for: `✅ [Server] Assertion valid. New counter: X`

4. **Verify counter increment:**
   ```sql
   SELECT key_id, counter, updated_at
   FROM user_device_keys
   WHERE user_id = '<your-user-id>';
   ```
   
   **Expected:**
   - `counter` should be `1` (or higher if you submitted multiple times)
   - `updated_at` should be recent

---

### Test 3: Self-Healing (Invalid Key Recovery)

**What happens:**
- If device key becomes invalid → iOS detects error → Clears key → Re-registers → Retries

**How to test:**

1. **Manually invalidate the key:**
   ```sql
   -- Delete the device key
   DELETE FROM user_device_keys 
   WHERE user_id = '<your-user-id>';
   ```

2. **Submit a score** from iOS app

3. **Watch the self-healing:**
   
   **iOS Console:**
   - Look for: `⚠️ [RhythmGameService] Attestation failed. Attempting self-healing...`
   - Look for: `🔐 [RhythmGameService] Re-signing request with new device key...`
   - Look for: `✅ [RhythmGameService] Score submitted successfully`
   
   **Expected:**
   - App should automatically re-register and retry
   - Score should submit successfully after retry
   - New key should be in database

---

### Test 4: Simulator Fallback

**What happens:**
- On simulator, App Attest is not supported
- App should gracefully skip attestation

**How to test:**

1. **Run app on iOS Simulator**

2. **Submit a score**

3. **Check logs:**
   - iOS: `⚠️ [AttestationService] App Attestation not supported - returning simulator values`
   - Supabase: `⚠️ Simulator detected - skipping attestation verification`
   
   **Expected:**
   - Score should still submit successfully
   - No errors, just warnings

---

## 🔍 Monitoring Commands

### Watch Fly.io Logs in Real-Time
```bash
cd attestation-server
fly logs --app tunetown-attestation --follow
```

### Check Supabase Function Status
```bash
# If you have Supabase CLI
supabase functions list
supabase functions logs register-device --tail
supabase functions logs rhythm-game-submit-run --tail
```

### Database Queries

**Check all registered devices:**
```sql
SELECT 
  u.email,
  udk.key_id,
  udk.counter,
  udk.created_at,
  udk.updated_at
FROM user_device_keys udk
JOIN auth.users u ON u.id = udk.user_id
ORDER BY udk.created_at DESC;
```

**Check recent registrations:**
```sql
SELECT COUNT(*) as total_keys,
       COUNT(DISTINCT user_id) as unique_users,
       MAX(created_at) as latest_registration
FROM user_device_keys;
```

---

## 🐛 Troubleshooting

### Issue: "Device not registered" error

**Check:**
1. Is there a row in `user_device_keys` for your user?
2. Does the `key_id` match what iOS is sending?
3. Check Supabase function logs for detailed error

**Fix:**
- Clear UserDefaults key: `TuneTown_Attestation_KeyID`
- Reinstall app or clear app data
- App will auto-register on next launch

### Issue: "attestation_verification_failed"

**Check Fly.io logs:**
```bash
fly logs --app tunetown-attestation | tail -20
```

**Common causes:**
- Bundle ID mismatch (should be `com.liglius.tunetown`)
- Team ID mismatch (should be `9QB979GJ6G`)
- Challenge expired or invalid
- Attestation object corrupted

### Issue: "Invalid signature" on assertions

**Check:**
1. Are the exact JSON bytes being signed matching what's verified?
2. Is the counter incrementing properly?
3. Is the public key in PEM format (not JWK)?

**Debug:**
- Add logging in `_verify_assertion.ts` to see the payload being verified
- Compare hash of payload on iOS vs server

---

## ✅ Success Checklist

- [ ] Fly.io service responds to health check
- [ ] Device registration completes on first app launch
- [ ] Public key stored in database (PEM format)
- [ ] Score submission works with attestation
- [ ] Counter increments with each submission
- [ ] Self-healing works (invalid key → auto re-register)
- [ ] Simulator fallback works (no errors, just warnings)
- [ ] No errors in any logs (Supabase, Fly.io, iOS)

---

## 🎯 Quick Test Script

Run this to verify basic connectivity:

```bash
# Test Fly.io service
curl https://tunetown-attestation.fly.dev/

# Test error handling
curl -X POST https://tunetown-attestation.fly.dev/verify/attestation \
  -H "Content-Type: application/json" \
  -d '{"attestation_base64":"invalid","challenge":"test","key_id":"test"}'

# Watch logs
cd attestation-server && fly logs --app tunetown-attestation --follow
```

---

## 📱 iOS Testing Tips

1. **Use a real device** - App Attest doesn't work on simulator
2. **Check Xcode console** - All attestation logs are prefixed with 🔐
3. **Clear UserDefaults** if you want to force re-registration:
   - Delete app and reinstall, OR
   - Add debug code to clear: `UserDefaults.standard.removeObject(forKey: "TuneTown_Attestation_KeyID")`
4. **Monitor network requests** - Use Charles Proxy or Xcode Network Inspector to see the exact requests being sent

---

## 🎉 Expected Behavior

When everything works correctly:

1. **First Launch:**
   - App registers device automatically
   - No user interaction needed
   - Public key stored in database

2. **Score Submissions:**
   - Every score submission is cryptographically signed
   - Counter increments automatically
   - No noticeable performance impact

3. **Error Recovery:**
   - If key becomes invalid, app automatically re-registers
   - User doesn't see any errors
   - Seamless experience

This provides strong security against:
- ✅ Score manipulation
- ✅ Replay attacks
- ✅ Man-in-the-middle attacks
- ✅ Fake client apps
