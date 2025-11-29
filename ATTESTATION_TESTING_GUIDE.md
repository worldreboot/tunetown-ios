# Attestation Flow Testing Guide

## Overview
This guide helps you test the complete Apple App Attestation flow:
1. **iOS Client** → Generates attestation
2. **Supabase `register-device`** → Delegates to Fly.io
3. **Fly.io Service** → Verifies attestation cryptographically
4. **Supabase** → Stores public key
5. **iOS Client** → Signs requests with assertions
6. **Supabase `rhythm-game-submit-run`** → Verifies assertions

## Prerequisites
- ✅ Fly.io service deployed at `https://tunetown-attestation.fly.dev/`
- ✅ Supabase functions deployed
- ✅ iOS app with `AttestationService` integrated
- ✅ User authenticated in Supabase

---

## Test 1: Verify Fly.io Service Health

```bash
# Health check
curl https://tunetown-attestation.fly.dev/

# Expected: "TuneTown Attestation Service Running"
```

---

## Test 2: Test Device Registration (Full Flow)

### Step 1: Trigger Registration from iOS App

1. **Open your iOS app** on a **real device** (not simulator - App Attest doesn't work on simulators)
2. **Log in** to ensure you have a valid Supabase session
3. The app should automatically call `AttestationService.shared.registerDevice(userId:)` on first launch or login

### Step 2: Monitor Logs

**Fly.io Service Logs:**
```bash
cd attestation-server
fly logs --app tunetown-attestation
```

**Supabase Function Logs:**
- Go to Supabase Dashboard → Edge Functions → `register-device` → Logs
- Or use: `supabase functions logs register-device`

### Step 3: Verify Database

Check that the device key was stored:
```sql
SELECT id, user_id, key_id, 
       LEFT(public_key, 50) as public_key_preview,
       counter, created_at
FROM user_device_keys
ORDER BY created_at DESC
LIMIT 5;
```

**Expected:**
- New row with your `user_id`
- `key_id` should be a long string (Apple's key identifier)
- `public_key` should start with `-----BEGIN PUBLIC KEY-----` (PEM format)
- `counter` should be `0`

---

## Test 3: Test Request Signing (Score Submission)

### Step 1: Play a Rhythm Game

1. **Open the rhythm game** in your iOS app
2. **Play and complete** a song
3. **Submit your score** - this should trigger `RhythmGameService.submitRun()` with attestation

### Step 2: Monitor the Flow

**Check Supabase Function Logs:**
- Go to `rhythm-game-submit-run` function logs
- Look for:
  - `🔐 [rhythm-game-submit-run] Received Key ID`
  - `🔐 [verifyAssertion] Delegating to external service`
  - `✅ [verifyAssertion] Success! New counter: X`

**Check Fly.io Service Logs:**
```bash
fly logs --app tunetown-attestation
```

Look for:
- `🔐 [Server] Verifying assertion...`
- `✅ [Server] Assertion valid. New counter: X`

### Step 3: Verify Counter Increment

```sql
SELECT key_id, counter, updated_at
FROM user_device_keys
WHERE user_id = '<your-user-id>'
ORDER BY updated_at DESC;
```

**Expected:**
- `counter` should increment with each signed request
- `updated_at` should reflect the latest submission

---

## Test 4: Manual API Testing (Advanced)

If you want to test the Fly.io service directly, you'll need real attestation data from your iOS app.

### Get Attestation Data from iOS

Add this debug code temporarily to `AttestationService.swift`:

```swift
// In registerDevice(), after getting attestation:
print("🔐 DEBUG: Attestation Base64:")
print(attestation.base64EncodedString())
print("🔐 DEBUG: Key ID:")
print(keyId)
print("🔐 DEBUG: Challenge:")
print(challenge)
```

Then copy these values and test:

```bash
# Test attestation verification endpoint
curl -X POST https://tunetown-attestation.fly.dev/verify/attestation \
  -H "Content-Type: application/json" \
  -d '{
    "attestation_base64": "<paste-attestation-base64>",
    "challenge": "<paste-challenge>",
    "key_id": "<paste-key-id>"
  }'

# Expected response:
# {"valid":true,"publicKey":"-----BEGIN PUBLIC KEY-----\n..."}
```

---

## Test 5: Error Scenarios

### Test Invalid Attestation

```bash
curl -X POST https://tunetown-attestation.fly.dev/verify/attestation \
  -H "Content-Type: application/json" \
  -d '{
    "attestation_base64": "invalid",
    "challenge": "test",
    "key_id": "test"
  }'

# Expected: {"valid":false,"error":"..."}
```

### Test Missing Device Registration

1. **Clear the device key** from database:
```sql
DELETE FROM user_device_keys WHERE user_id = '<your-user-id>';
```

2. **Try to submit a score** from iOS app
3. **Expected:** Should get `device_not_registered` error
4. **Expected:** iOS client should auto-retry and re-register (self-healing)

---

## Test 6: Simulator Fallback

On iOS Simulator, App Attest is not supported. Verify the fallback works:

1. **Run app on simulator**
2. **Submit a score**
3. **Check logs** - should see:
   - `⚠️ [AttestationService] App Attestation not supported - returning simulator values`
   - `⚠️ Simulator detected - skipping attestation verification`

---

## Troubleshooting

### Issue: "Device not registered" error

**Solution:**
- Check if `user_device_keys` table has a row for your user
- Verify the `key_id` matches what iOS is sending
- Check Supabase function logs for errors

### Issue: "attestation_verification_failed"

**Check:**
1. Fly.io service logs for detailed error
2. Bundle ID matches: `com.liglius.tunetown`
3. Team ID matches: `9QB979GJ6G`
4. Challenge is valid and recent

### Issue: "Invalid signature" on assertions

**Check:**
1. The exact JSON bytes being signed match what's being verified
2. Counter is incrementing properly
3. Public key format is PEM (not JWK)

### Issue: Fly.io service not responding

**Check:**
```bash
fly status --app tunetown-attestation
fly logs --app tunetown-attestation
```

---

## Success Criteria

✅ **Device Registration:**
- iOS app successfully registers device
- Public key stored in database
- No errors in Supabase or Fly.io logs

✅ **Score Submission:**
- Score submits successfully with attestation
- Counter increments with each submission
- No signature verification errors

✅ **Self-Healing:**
- If device key is invalid, iOS automatically re-registers
- No manual intervention needed

---

## Quick Test Checklist

- [ ] Fly.io service responds to health check
- [ ] Device registration completes successfully
- [ ] Public key stored in database (PEM format)
- [ ] Score submission works with attestation
- [ ] Counter increments correctly
- [ ] Simulator fallback works
- [ ] Error handling works (invalid key → re-registration)
