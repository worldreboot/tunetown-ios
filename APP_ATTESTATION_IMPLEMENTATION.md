# App Attestation Implementation Guide

## Status: In Progress

This document tracks the implementation of Apple DeviceCheck App Attestation for securing rhythm game score submissions.

## ✅ Completed

1. **Database Migration** - Created `user_device_keys` table
2. **get-challenge Edge Function** - Returns random challenges for attestation
3. **AttestationService.swift** - iOS client service for App Attestation
4. **Database schema** - Table structure ready

## 🚧 Remaining Implementation Steps

### Step 1: Create register-device Edge Function

Location: `tune64/supabase/functions/register-device/index.ts`

**Requirements:**
- Receives key_id, attestation_object (CBOR base64), and challenge
- Verifies the attestation object with Apple's servers
- Extracts and stores the public key
- Associates key with user_id
- Returns success/error

**Note:** Full CBOR/ASN.1 verification is complex. For initial implementation:
- Store attestation_object as-is for now
- Verify basic structure
- Extract public key (simplified approach)
- Can enhance with full verification later

### Step 2: Update RhythmGameService

Location: `TuneTown/Services/RhythmGameService.swift`

**Changes needed:**
- Modify `submitRun()` to accept `keyId` and `assertion` parameters
- Add headers to FunctionInvokeOptions:
  ```swift
  headers: [
      "x-attest-key-id": keyId,
      "x-attest-assertion": assertion
  ]
  ```

### Step 3: Update RhythmGameView

Location: `TuneTown/Views/RhythmGameView.swift`

**Changes needed:**
- Before calling `submitRun()`, sign the payload:
  ```swift
  let signature = try await AttestationService.shared.signRequest(body: payload)
  ```
- Pass signature to `submitRun()` along with payload

### Step 4: Update Backend Verification

Location: `tune64/supabase/functions/rhythm-game-submit-run/index.ts`

**Changes needed:**
1. Extract attestation headers
2. Verify assertion signature
3. Check counter (prevent replay)
4. Update counter after successful verification

**Simplified approach:**
- For initial implementation, verify key_id exists for user
- Check counter increment
- Verify assertion format (basic)
- Full crypto verification can be added later

### Step 5: Device Registration Trigger

Location: `TuneTown/App/ContentView.swift` or login flow

**Changes needed:**
- Call `AttestationService.shared.registerDevice(userId:)` after user logs in
- Handle errors gracefully (simulator, etc.)
- Only register once per device

## 🔐 Security Features

Once complete, this provides:

1. **App Authenticity** - Only legitimate app instances can submit scores
2. **Request Integrity** - Tampered requests are detected and rejected
3. **Replay Prevention** - Counter ensures requests can't be replayed
4. **Device Binding** - Keys are tied to specific devices/users

## 📝 Implementation Notes

### Simulator Support

App Attestation doesn't work on simulators. The code handles this by:
- Returning "SIMULATOR" keyId/assertion
- Backend can skip verification for "SIMULATOR" in dev mode

### JSON Encoding Consistency

**CRITICAL:** The same JSON must be hashed on client and server:
- Client: Uses `JSONEncoder` with `.sortedKeys`
- Server: Must use identical stringification
- Consider using raw request body if possible

### Counter Management

The counter must:
- Start at 0 for new keys
- Increment with each request
- Never decrease
- Fail if counter <= lastCounter

## 🚀 Deployment Order

1. Deploy database migration
2. Deploy get-challenge function
3. Deploy register-device function (simplified)
4. Deploy updated rhythm-game-submit-run function
5. Update iOS app code
6. Test with real device (not simulator)
7. Enhance verification gradually

## ⚠️ Important Considerations

- **Full verification requires**: CBOR decoding, ASN.1 parsing, ECDSA verification
- **Libraries needed**: Consider `cbor-x`, `iso-webcrypto`, or similar
- **Performance**: Verification adds ~10-50ms per request
- **Error handling**: Must gracefully handle attestation failures

## 📚 Resources

- [Apple DCAppAttestService Docs](https://developer.apple.com/documentation/devicecheck/dcappattservice)
- [WebAuthn/CBOR specs](https://www.w3.org/TR/webauthn/)
- [CBOR specification](https://cbor.io/)

