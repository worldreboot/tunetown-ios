# Critical JSON Encoding Fix - Final Implementation

## ✅ All Critical Fixes Applied

### Fix #1: Standard JSONEncoder ✅
- Removed custom canonical JSON function
- Now uses `JSONEncoder` with `.sortedKeys`
- Ensures deterministic output matching V8 behavior

### Fix #2: COSE to JWK Conversion ✅
- Added `coseToJwk()` function in `register-device`
- Stores public keys as JWK format
- Can be imported directly by `crypto.subtle.importKey()`

### Fix #3: Cryptographic Verification ✅
- Complete verification module in `_verify_assertion.ts`
- Verifies using raw request body bytes
- Validates counter and signature

---

## ⚠️ Important: Client-Server Body Transmission

### The Challenge

**Client signs:** Specific JSON bytes
**Client must send:** Those exact same bytes
**Problem:** Supabase Swift client re-encodes dictionaries

### Solution Options

#### Option A: Base64 Wrapper (Recommended for Simplicity)

**Client sends:**
```swift
let base64Body = signedBodyData.base64EncodedString()
let wrapperBody: [String: AnyCodable] = [
    "raw_body_base64": AnyCodable(base64Body)
]
```

**Backend receives and uses:**
```typescript
// Check if body is wrapped
let rawBodyText: string;
if (body.raw_body_base64 && typeof body.raw_body_base64 === "string") {
  rawBodyText = atob(body.raw_body_base64);
  // Re-parse actual body for processing
  body = JSON.parse(rawBodyText);
} else {
  // Normal flow - body was sent directly
  rawBodyText = rawBodyText; // Use already-read raw body
}
```

#### Option B: Custom HTTP Request (More Direct)

**Client makes direct HTTP request:**
```swift
let url = URL(string: "\(supabaseURL)/functions/v1/rhythm-game-submit-run")!
var request = URLRequest(url: url)
request.httpMethod = "POST"
request.setValue("application/json", forHTTPHeaderField: "Content-Type")
request.setValue(keyId, forHTTPHeaderField: "x-attest-key-id")
request.setValue(assertion, forHTTPHeaderField: "x-attest-assertion")
request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
request.httpBody = signedBodyData  // Send exact signed bytes

let (data, response) = try await URLSession.shared.data(for: request)
```

---

## 📋 Recommended Implementation Order

1. **Start with Option A** (base64 wrapper) - simpler integration
2. **Test thoroughly** - ensure verification works
3. **Move to Option B** (custom HTTP) later if needed for performance

---

## ✅ Current Status

- ✅ Backend reads raw body correctly
- ✅ Verification uses raw bytes
- ✅ JSON encoding uses standard JSONEncoder
- ✅ COSE→JWK conversion complete
- 🚧 Client needs to send exact signed bytes (choose Option A or B)

All critical technical fixes are complete! 🎉

