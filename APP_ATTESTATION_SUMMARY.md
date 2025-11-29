# App Attestation Implementation Summary

## ✅ What's Been Implemented

### 1. Database Setup
- ✅ Migration file: `tune64/supabase/migrations/20250127162111_create_user_device_keys.sql`
- ✅ Table `user_device_keys` with all required columns
- ✅ RLS policies configured
- ✅ Indexes for performance

### 2. iOS Client Service
- ✅ `TuneTown/Services/AttestationService.swift` - Complete implementation
  - Key ID management (stored in UserDefaults)
  - Device registration flow
  - Request signing with sorted JSON keys
  - Simulator support (returns "SIMULATOR" values)

### 3. Edge Functions
- ✅ `tune64/supabase/functions/get-challenge/index.ts` - Returns random UUID challenges

## 🚧 What Still Needs to Be Done

### Priority 1: Create register-device Function

**File:** `tune64/supabase/functions/register-device/index.ts`

**What it does:**
- Receives `key_id`, `attestation_object` (base64 CBOR), and `challenge`
- Verifies attestation (simplified version initially)
- Extracts public key from attestation
- Stores in `user_device_keys` table
- Links to authenticated user

**Simplified approach (for initial implementation):**
- Accept attestation_object
- Store it (can verify properly later)
- Extract basic metadata
- Return success

### Priority 2: Update RhythmGameService

**File:** `TuneTown/Services/RhythmGameService.swift`

**Changes needed:**
```swift
func submitRun(
    payload: [String: AnyCodable],
    keyId: String,
    assertion: String
) async throws -> SubmitRunResponse {
    let options = FunctionInvokeOptions(
        headers: [
            "x-attest-key-id": keyId,
            "x-attest-assertion": assertion
        ],
        body: payload
    )
    
    let response: SubmitRunResponse = try await SupabaseManager.client
        .functions
        .invoke("rhythm-game-submit-run", options: options)
    
    return response
}
```

### Priority 3: Update RhythmGameView

**File:** `TuneTown/Views/RhythmGameView.swift`

**In `submitScore()` function, before calling `submitRun()`:**
```swift
// Build payload first
let payload: [String: AnyCodable] = [
    "drop_id": AnyCodable(drop.id),
    "perfect": AnyCodable(perfectCount),
    // ... all other fields
]

// Sign the payload
let signature = try await AttestationService.shared.signRequest(body: payload)

// Submit with signature
let response = try await RhythmGameService.shared.submitRun(
    payload: payload,
    keyId: signature.keyId,
    assertion: signature.assertion
)
```

### Priority 4: Update Backend Verification

**File:** `tune64/supabase/functions/rhythm-game-submit-run/index.ts`

**At the beginning of the handler, after auth check:**
```typescript
// Extract attestation headers
const keyId = req.headers.get("x-attest-key-id");
const assertionB64 = req.headers.get("x-attest-assertion");

// Skip verification for simulator/dev
if (keyId !== "SIMULATOR" && keyId && assertionB64) {
  // Verify device is registered for this user
  const { data: keyData } = await serviceClient
    .from("user_device_keys")
    .select("public_key, counter")
    .eq("key_id", keyId)
    .eq("user_id", userData.user.id)
    .single();
  
  if (!keyData) {
    return new Response(JSON.stringify({ error: "device_not_registered" }), {
      status: 403,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
  
  // TODO: Verify assertion signature (simplified for now)
  // TODO: Check and update counter
}
```

### Priority 5: Device Registration Trigger

**Where:** App launch or after login

**File:** `TuneTown/App/ContentView.swift` or login handler

```swift
// After successful login
Task {
    do {
        let userId = session.user.id.uuidString
        try await AttestationService.shared.registerDevice(userId: userId)
    } catch {
        // Log but don't block user
        print("⚠️ Device registration failed: \(error)")
    }
}
```

## 🎯 Implementation Order

1. **Create register-device function** (simplified version)
2. **Update RhythmGameService** (add header support)
3. **Update RhythmGameView** (sign before submit)
4. **Update backend** (basic verification)
5. **Add registration trigger** (app launch)
6. **Test on real device**

## ⚠️ Important Notes

1. **Simulator Handling**: Code returns "SIMULATOR" - backend should skip verification
2. **JSON Consistency**: Both client and server must use sorted keys for hashing
3. **Counter Management**: Prevents replay attacks - must increment monotonically
4. **Full Verification**: CBOR/ASN.1 verification is complex - start simple, enhance later

## 📚 Files Created/Modified

### Created:
- `tune64/supabase/migrations/20250127162111_create_user_device_keys.sql`
- `TuneTown/Services/AttestationService.swift`
- `tune64/supabase/functions/get-challenge/index.ts`
- This summary document

### Needs Modification:
- `TuneTown/Services/RhythmGameService.swift`
- `TuneTown/Views/RhythmGameView.swift`
- `tune64/supabase/functions/rhythm-game-submit-run/index.ts`
- Create: `tune64/supabase/functions/register-device/index.ts`

## 🚀 Getting Started

The foundation is complete! Follow the "Implementation Order" above to finish the integration. Each step is relatively straightforward now that the core infrastructure is in place.

