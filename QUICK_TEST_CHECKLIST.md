# Quick Attestation Testing Checklist

## 🚀 Quick Test (5 minutes)

### Step 1: Build & Run on Real Device
- [ ] Build app on real iPhone/iPad (not simulator)
- [ ] App launches successfully
- [ ] Log in to your account

### Step 2: Check Registration Logs
**In Xcode Console, look for:**
- [ ] `🔐 [AttestationService] Starting device registration`
- [ ] `✅ [AttestationService] Device registered successfully`
- [ ] `✅ [ContentView] Device registered for App Attestation`

**If you see these:** ✅ Registration is working!

### Step 3: Test Score Submission
- [ ] Play a rhythm game (any song)
- [ ] Complete the run
- [ ] Submit the score

**In Xcode Console, look for:**
- [ ] `🔐 [RhythmGameView] Signing run data for App Attestation...`
- [ ] `✅ [AttestationService] Received signature from Apple`
- [ ] `✅ [RhythmGameService] Score submitted successfully with App Attestation`

**If you see these:** ✅ Score submission with attestation is working!

### Step 4: Verify in Database
**Run this SQL in Supabase SQL Editor:**
```sql
SELECT key_id, counter, created_at, updated_at 
FROM user_device_keys 
WHERE user_id = (SELECT id FROM auth.users WHERE email = 'your-email@example.com')
ORDER BY created_at DESC
LIMIT 5;
```

**Expected Result:**
- At least 1 row with your device's `key_id`
- `counter` should be a number (0 or higher)
- `public_key` column contains JSON

**If you see a row:** ✅ Device is registered in database!

---

## ⚠️ Simulator Testing

**On iOS Simulator:**
- You'll see: `⚠️ App Attestation not supported`
- This is **expected and correct** - simulators can't use Secure Enclave
- Score submissions will work but bypass attestation

---

## 🔍 Detailed Verification

### Check Backend Logs:
1. Go to: **Supabase Dashboard → Edge Functions → rhythm-game-submit-run → Logs**
2. Look for recent submissions
3. Should see: `✅ Assertion verification successful`

### Verify Counter is Working:
After submitting multiple scores:
```sql
SELECT key_id, counter 
FROM user_device_keys 
WHERE user_id = '<your-user-id>';
```

The `counter` should increase with each submission (prevents replay attacks).

---

## ❌ If Something's Not Working

### "Device not registered" error:
- **Fix:** Log out and log back in to trigger registration

### "Assertion verification failed":
- **Fix:** Check backend logs for specific error message
- Verify JSON encoding is consistent (sorted keys)

### No attestation logs at all:
- **Fix:** Check if App Attest capability is enabled in portal
- Verify provisioning profile includes entitlement

---

## ✅ Success Indicators

**Everything is working if:**
1. ✅ Device registers on app launch (real device only)
2. ✅ Score submissions include attestation signatures
3. ✅ Backend verifies signatures successfully
4. ✅ Counter increments on each submission
5. ✅ No errors in Xcode console or backend logs

**That's it!** Your attestation is working correctly.

