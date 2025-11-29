# Device Registration Error Fix

## 🔧 What We Fixed

### 1. **Inlined CORS Headers**
- **Issue:** The `register-device` function was importing CORS headers from a shared file that might not resolve correctly during deployment
- **Fix:** Inlined the CORS headers directly into the function file (same as other attestation functions)

### 2. **Improved Error Logging**
- **Backend:** Added detailed error message and stack trace logging in the catch block
- **Frontend:** Added better error message extraction from server responses

### 3. **Deployed Updated Function**
- Version 2 of `register-device` is now live with these fixes

---

## 📊 Current Status

Based on your logs, the attestation flow is working up to the backend registration step:

✅ **Working:**
- Key ID generation
- Challenge request from server
- Attestation request from Apple
- Attestation received from Apple

❌ **Failing:**
- Sending attestation to backend (HTTP 400 error)

---

## 🔍 Next Steps to Debug

### 1. **Try Registration Again**
Now that we've deployed the fixed function, try logging in again. The improved error logging should give us more details.

### 2. **Check Backend Logs**
Go to: **Supabase Dashboard → Edge Functions → register-device → Logs**

Look for:
- `❌ [register-device] Error: <specific error message>`
- `❌ [register-device] Stack: <stack trace>`

This will tell us exactly what's failing during attestation decoding or key extraction.

### 3. **Check Client Logs**
In Xcode console, you should now see more detailed error messages like:
- `❌ [AttestationService] Device registration failed: <error message>`

---

## 🎯 Possible Issues & Solutions

### Issue 1: CBOR Decoding Failure
**Symptom:** Error mentions "Invalid attestation object structure" or "Missing authData"

**Possible Causes:**
- Attestation object format mismatch
- Base64 encoding issue
- CBOR library incompatibility

**Solution:** Check backend logs for specific CBOR decoding errors

### Issue 2: Public Key Extraction Failure
**Symptom:** Error mentions "Failed to extract and convert public key"

**Possible Causes:**
- AuthData structure different than expected
- COSE key format issue
- Missing X/Y coordinates

**Solution:** Backend logs will show which step failed

### Issue 3: Database Insert Failure
**Symptom:** Error mentions "database_error"

**Possible Causes:**
- RLS policy blocking insert
- Missing required columns
- Duplicate key constraint

**Solution:** Check database logs and RLS policies

---

## ✅ Expected Behavior After Fix

When registration works correctly, you should see:

**Client Logs:**
```
✅ [AttestationService] Device registered successfully
✅ [ContentView] Device registered for App Attestation
```

**Backend Logs:**
```
✅ [register-device] Device registered successfully: <uuid>
```

**Database:**
- Row added to `user_device_keys` table
- `key_id` matches the one in client logs
- `public_key` contains JWK JSON
- `counter` is 0

---

## 📝 Testing Checklist

- [ ] Build and run app on real device
- [ ] Log in (or log out and log back in)
- [ ] Check Xcode console for registration logs
- [ ] Check Supabase Edge Function logs for detailed errors
- [ ] Verify database has new row in `user_device_keys`
- [ ] Try submitting a score (attestation should work if registration succeeded)

---

**The updated function is now deployed. Try logging in again and check the logs for more detailed error information!**

