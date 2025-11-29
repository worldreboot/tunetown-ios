# Critical App Attestation Fixes - Implementation Guide

## 🎯 Overview

This document addresses **three critical technical pitfalls** identified in the initial App Attestation implementation plan. These fixes are **mandatory** - without them, the security is compromised.

---

## 🔴 Critical Issue #1: Public Key Extraction (FIXED)

### The Problem
You cannot "simply" extract the public key. Apple sends the key wrapped inside a binary **CBOR** object, which is inside an **AuthData** byte array.

**If you just save the raw blob to the database, you cannot verify signatures later.**

### The Solution ✅

**File:** `tune64/supabase/functions/register-device/index.ts`

**Status:** ✅ **IMPLEMENTED**

The `register-device` function now:
1. Decodes the CBOR attestation object using `cbor-x` library
2. Extracts the `authData` byte array
3. Parses the AuthData structure to find the Credential Public Key
4. Stores the public key in a format that can be used for verification

**Key Code:**
```typescript
const attestationBuffer = base64Decode(body.attestation_object);
const decodedAttestation = cborDecode(attestationBuffer);
const authData = decodedAttestation.authData;
const credentialPublicKeyCbor = extractPublicKeyFromAuthData(authData);
```

---

## 🔴 Critical Issue #2: JSON Canonicalization (FIXED)

### The Problem
**This is the #1 reason App Attestation fails.**

In Swift, a Dictionary `[String: AnyCodable]` is **unordered**:
- Swift might serialize: `{"a": 1, "b": 2}`
- Deno might receive: `{"b": 2, "a": 1}`
- **Result:** The hashes are different. The signature fails. **Every time.**

### The Solution ✅

**File:** `TuneTown/Services/AttestationService.swift`

**Status:** ✅ **IMPLEMENTED**

Created `createCanonicalJSON()` function that:
1. Recursively sorts all dictionary keys alphabetically
2. Ensures consistent JSON structure
3. Handles nested objects and arrays
4. Properly escapes special characters

**Key Code:**
```swift
// Create canonical JSON string with sorted keys (recursive)
let canonicalJsonString = createCanonicalJSON(from: bodyDict)
let jsonData = canonicalJsonString.data(using: .utf8)
```

**CRITICAL:** The backend MUST use the **exact same canonical JSON** when verifying.

---

## 🔴 Critical Issue #3: Cryptographic Verification (IN PROGRESS)

### The Problem
If you verify the format but not the cryptographic signature, **you have achieved 0% security.**

A hacker can just send a valid KeyID (which is public) and a string called "fake_assertion". If your code only checks "Does `assertion` exist?", the hacker gets in.

### The Solution ⚠️

**File:** `tune64/supabase/functions/rhythm-game-submit-run/index.ts`

**Status:** ⚠️ **NEEDS IMPLEMENTATION**

**Required Steps:**

1. **Extract assertion headers:**
```typescript
const keyId = req.headers.get("x-attest-key-id");
const assertionB64 = req.headers.get("x-attest-assertion");

// Skip for simulator
if (keyId === "SIMULATOR") {
  // Skip verification in dev mode
}
```

2. **Fetch public key from database:**
```typescript
const { data: keyData } = await serviceClient
  .from("user_device_keys")
  .select("public_key, counter")
  .eq("key_id", keyId)
  .eq("user_id", userData.user.id)
  .single();
```

3. **Decode CBOR assertion:**
```typescript
import { decode as cborDecode } from "https://deno.land/x/cbor@v1.4.1/index.js";

const assertionBuffer = base64Decode(assertionB64);
const decodedAssertion = cborDecode(assertionBuffer);
const authenticatorData = decodedAssertion.authenticatorData;
const signature = decodedAssertion.signature;
```

4. **Recreate client data hash (MUST match client):**
```typescript
// CRITICAL: Use the same canonical JSON as the client
// Get raw request body before JSON parsing to ensure exact match
const rawBody = await req.text();
const bodyJson = JSON.parse(rawBody);

// Recreate canonical JSON (same algorithm as client)
const canonicalJson = createCanonicalJSON(bodyJson);
const msgHashBuffer = await crypto.subtle.digest(
  "SHA-256",
  new TextEncoder().encode(canonicalJson)
);
```

5. **Verify counter (replay attack prevention):**
```typescript
// Parse counter from authenticatorData (bytes 33-36, big-endian)
const view = new DataView(
  authenticatorData.buffer,
  authenticatorData.byteOffset,
  authenticatorData.byteLength
);
const newCounter = view.getUint32(33, false); // Big-endian

// Check counter is incrementing
if (newCounter <= keyData.counter) {
  throw new Error("Replay attack detected: Counter too low");
}
```

6. **Verify cryptographic signature:**
```typescript
// Concatenate authenticatorData + clientDataHash
const nonce = new Uint8Array(authenticatorData.length + msgHashBuffer.byteLength);
nonce.set(authenticatorData);
nonce.set(new Uint8Array(msgHashBuffer), authenticatorData.length);

// Import public key (from stored CBOR-encoded credential public key)
const publicKey = await importPublicKey(keyData.public_key);

// Verify signature using Web Crypto API
const isValid = await crypto.subtle.verify(
  {
    name: "ECDSA",
    hash: "SHA-256",
  },
  publicKey,
  signature,
  nonce
);

if (!isValid) {
  throw new Error("Invalid signature");
}

// Update counter in database
await serviceClient
  .from("user_device_keys")
  .update({ counter: newCounter })
  .eq("key_id", keyId);
```

---

## 📋 Implementation Checklist

### ✅ Completed
- [x] Database migration for `user_device_keys`
- [x] `get-challenge` Edge Function
- [x] `AttestationService.swift` with canonical JSON
- [x] `register-device` function with CBOR decoding
- [x] Public key extraction from AuthData

### ⚠️ Needs Implementation
- [ ] Backend assertion verification in `rhythm-game-submit-run`
- [ ] Public key import function for verification
- [ ] Counter verification logic
- [ ] Cryptographic signature verification

### 📝 Integration Needed
- [ ] Update `RhythmGameService` to send headers
- [ ] Update `RhythmGameView` to sign payloads
- [ ] Add device registration trigger (app launch)

---

## 🔐 Security Implications

### Without These Fixes:
- ❌ Public key can't be extracted → signatures can't be verified
- ❌ JSON order mismatch → signatures always fail
- ❌ No crypto verification → hackers can forge requests

### With These Fixes:
- ✅ Proper key extraction → signatures can be verified
- ✅ Canonical JSON → consistent hashing
- ✅ Crypto verification → tampered requests rejected
- ✅ Counter checks → replay attacks prevented

---

## 🚨 Critical Next Steps

1. **Implement assertion verification** in `rhythm-game-submit-run/index.ts`
2. **Add canonical JSON function** to backend (match client algorithm)
3. **Test with real device** (simulator won't work)
4. **Monitor for verification failures** (might need to adjust)

---

## 📚 Resources

- [WebAuthn Specification](https://www.w3.org/TR/webauthn/)
- [CBOR Specification](https://cbor.io/)
- [Apple DCAppAttestService Docs](https://developer.apple.com/documentation/devicecheck/dcappattservice)

---

## ⚠️ Important Notes

1. **Full CBOR/COSE parsing is complex** - Consider using a library like `@simplewebauthn/server` if compatible with Deno
2. **JSON canonicalization is critical** - Must match exactly between client and server
3. **Counter management is essential** - Prevents replay attacks
4. **Start with simplified verification** - Can enhance incrementally, but don't skip crypto verification entirely

---

## ✅ Status Summary

- **Architecture:** ✅ Correct
- **Database:** ✅ Correct  
- **Client Service:** ✅ Correct (with canonical JSON fix)
- **Device Registration:** ✅ Implemented (with CBOR decoding)
- **Assertion Verification:** ⚠️ **NEEDS IMPLEMENTATION** (this is the critical missing piece)

