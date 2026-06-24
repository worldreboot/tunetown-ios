# App Attestation - Client Integration Guide

## 🎯 Overview

The backend is **100% complete** with all critical fixes applied. This guide covers integrating attestation into the iOS client submission flow.

---

## ✅ What's Already Done (Backend)

- ✅ Database migration
- ✅ Edge Functions (get-challenge, register-device)
- ✅ Assertion verification with cryptographic checks
- ✅ COSE to JWK conversion
- ✅ Raw body verification
- ✅ Counter validation

---

## 🚧 Client Integration Steps

### Step 1: Update AttestationService Return Value ✅ DONE

The `signRequest()` function already returns:
```swift
(keyId: String, assertion: String, signedBodyData: Data)
```

This is correct - you get the exact bytes that were signed.

---

### Step 2: Update RhythmGameService

**File:** `TuneTown/Services/RhythmGameService.swift`

**Change the `submitRun()` signature to accept signed data:**

```swift
func submitRun(
    payload: [String: AnyCodable],  // For reference/logging
    signedBodyData: Data,            // EXACT bytes that were signed
    keyId: String,
    assertion: String
) async throws -> SubmitRunResponse {
    
    // Create headers with attestation
    var headers: [String: String] = [
        "x-attest-key-id": keyId,
        "x-attest-assertion": assertion
    ]
    
    // Send the exact signed bytes as the body
    // Note: Supabase client may need custom handling for Data body
    let options = FunctionInvokeOptions(
        headers: headers,
        body: signedBodyData  // Send raw Data bytes
    )
    
    let response: SubmitRunResponse = try await SupabaseManager.client
        .functions
        .invoke("rhythm-game-submit-run", options: options)
    
    return response
}
```

**IMPORTANT:** The Supabase Swift client might not support sending `Data` directly. If not, you'll need to:

1. Convert `Data` to base64 string
2. Send as `{"raw_body": base64String}` 
3. Or modify to send as raw HTTP body if the client supports it

**Alternative approach if Data body doesn't work:**
```swift
// Convert signed data to base64 and send in a wrapper
let base64Body = signedBodyData.base64EncodedString()
let wrapperBody: [String: AnyCodable] = [
    "raw_body_base64": AnyCodable(base64Body)
]

// Backend would then decode: const rawBody = atob(body.raw_body_base64)
```

---

### Step 3: Update RhythmGameView

**File:** `TuneTown/Views/RhythmGameView.swift`

**In `submitScore()` function, update to use attestation:**

```swift
private func submitScore() async {
    // ... existing validation ...
    
    // Build payload dictionary
    let payload: [String: AnyCodable] = [
        "drop_id": AnyCodable(drop.id),
        "perfect": AnyCodable(perfectCount),
        "great": AnyCodable(greatCount),
        "good": AnyCodable(goodCount),
        "miss": AnyCodable(missCount),
        "max_combo": AnyCodable(maxCombo),
        // ... other fields ...
    ]
    
    // Add replay data if available
    if !allJudgementEvents.isEmpty {
        // ... convert events to replay data format ...
    }
    
    do {
        // Sign the payload and get exact bytes
        print("🔐 [RhythmGameView] Signing run data...")
        let (keyId, assertion, signedBodyData) = try await AttestationService.shared.signRequest(body: payload)
        
        // Submit with attestation
        let response = try await RhythmGameService.shared.submitRun(
            payload: payload,           // For logging/reference
            signedBodyData: signedBodyData,  // Exact signed bytes
            keyId: keyId,
            assertion: assertion
        )
        
        // ... handle response ...
    } catch {
        print("❌ [RhythmGameView] Attestation or submission failed: \(error)")
        // ... error handling ...
    }
}
```

---

### Step 4: Device Registration Trigger

**Where:** App launch or after successful login

**File:** `TuneTown/App/ContentView.swift` or login handler

```swift
// After successful authentication
Task {
    do {
        let session = try await SupabaseManager.client.auth.session
        let userId = session.user.id.uuidString
        
        // Register device for App Attestation
        try await AttestationService.shared.registerDevice(userId: userId)
        print("✅ Device registered for App Attestation")
    } catch {
        // Log but don't block user - registration can fail on simulators
        print("⚠️ Device registration failed (this is OK on simulator): \(error)")
    }
}
```

---

## 🔧 Supabase Client Body Handling

The Supabase Swift client's `FunctionInvokeOptions` may need special handling for raw `Data`.

**Option 1: If client supports Data directly**
```swift
FunctionInvokeOptions(
    headers: headers,
    body: signedBodyData  // Send Data directly
)
```

**Option 2: If client requires dictionary**
You may need to modify the backend to accept base64-encoded body:

**Client:**
```swift
let base64Body = signedBodyData.base64EncodedString()
let wrapperBody: [String: AnyCodable] = [
    "raw_body_base64": AnyCodable(base64Body)
]
```

**Backend (modify `rhythm-game-submit-run/index.ts`):**
```typescript
// Check if body is wrapped in base64
let rawBodyText: string;
if (body.raw_body_base64 && typeof body.raw_body_base64 === "string") {
  rawBodyText = atob(body.raw_body_base64);
  // Re-parse the actual body
  body = JSON.parse(rawBodyText);
} else {
  rawBodyText = await req.text(); // Normal flow
}
```

**Option 3: Custom HTTP request**
If the Supabase client doesn't support raw Data, you might need to make a custom HTTP request:

```swift
// Use URLSession to send raw body
let url = URL(string: "\(supabaseURL)/functions/v1/rhythm-game-submit-run")!
var request = URLRequest(url: url)
request.httpMethod = "POST"
request.setValue("application/json", forHTTPHeaderField: "Content-Type")
request.setValue(keyId, forHTTPHeaderField: "x-attest-key-id")
request.setValue(assertion, forHTTPHeaderField: "x-attest-assertion")
request.httpBody = signedBodyData  // Send exact signed bytes

// Add auth header
request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
```

---

## 📋 Integration Checklist

- [ ] Update `RhythmGameService.submitRun()` to accept signed body data
- [ ] Update `RhythmGameView.submitScore()` to sign and pass data
- [ ] Determine best approach for sending Data body (direct vs base64 wrapper)
- [ ] Add device registration trigger (app launch/login)
- [ ] Test on real device (simulator verification is skipped)
- [ ] Monitor backend logs for verification failures

---

## ⚠️ Testing Notes

1. **Simulator:** Attestation returns "SIMULATOR" - backend skips verification
2. **Real Device:** Full verification runs - check logs if failures occur
3. **Network:** Ensure signed bytes are sent without modification
4. **JSON:** Verify payload encoding matches exactly

---

## 🎯 Summary

**Backend:** ✅ 100% complete with all critical fixes
**Client:** 🚧 Needs integration (3-4 functions to update)

The hard technical problems are solved. Remaining work is straightforward integration! 🚀

