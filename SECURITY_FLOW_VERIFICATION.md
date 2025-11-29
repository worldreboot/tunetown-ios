# App Attestation Security Flow Verification

## ✅ Our Implementation vs. Required Security Flow

### 1. Private Key in Secure Enclave ✅ **CORRECT**

**Required:** Private key must never leave the Secure Enclave hardware.

**Our Implementation:**
- ✅ Uses Apple's `DCAppAttestService.shared.generateAssertion()`
- ✅ Private key is generated and stored in Secure Enclave (Apple's hardware)
- ✅ We never access or read the private key
- ✅ Key never leaves the hardware chip

**Status:** ✅ **CORRECT** - Handled by Apple's API, we just call it.

---

### 2. Integrity: Cannot Modify Payload ✅ **CORRECT**

**Required Flow:**
1. Client hashes the exact payload bytes with SHA256
2. Client signs that hash with hardware private key
3. Server receives payload and assertion
4. Server hashes the payload bytes (same algorithm)
5. Server verifies signature against the hash
6. If payload was modified, signature won't match → Request rejected

**Our Implementation:**

**Client Side (`AttestationService.swift`):**
```swift
// 1. Create canonical JSON (sorted keys, deterministic)
let jsonData = try createCanonicalJSON(from: body)

// 2. Hash the EXACT bytes we will send
let clientDataHash = Data(SHA256.hash(data: jsonData))

// 3. Apple signs this hash using Secure Enclave
let assertion = try await service.generateAssertion(keyId, clientDataHash: clientDataHash)

// 4. Return the EXACT JSON bytes that were signed
return (keyId, assertion.base64EncodedString(), jsonData)
```

**Server Side (`rhythm-game-submit-run/index.ts`):**
```typescript
// 1. Read raw body bytes FIRST (before JSON parsing)
let rawBodyText = await req.text();
let verificationBody: string | Uint8Array = rawBodyText;

// 2. Send exact bytes to Fly.io for verification
const verificationResult = await verifyAssertion(
  assertionB64,
  verificationBody, // EXACT bytes that were signed
  keyData.public_key,
  keyData.counter
);
```

**Fly.io Service (`attestation-server/src/index.ts`):**
```typescript
// 1. Decode payload from base64 to get exact bytes
const payloadBuffer = Buffer.from(body.payload_base64, 'base64');

// 2. Verify assertion (node-app-attest library handles hashing and signature verification)
const result = verifyAssertion({
  assertion: Buffer.from(body.assertion_base64, 'base64'),
  payload: payloadBuffer, // Exact bytes
  publicKey: publicKeyPem,
  bundleIdentifier: BUNDLE_IDENTIFIER,
  teamIdentifier: TEAM_IDENTIFIER,
  signCount: body.last_counter
});
```

**What `node-app-attest`'s `verifyAssertion()` does internally:**
1. ✅ Hashes the payload with SHA256
2. ✅ Extracts signature from assertion (CBOR decoded)
3. ✅ Verifies ECDSA signature using public key
4. ✅ If signature doesn't match hash → throws error

**Attack Scenario:**
- Hacker modifies `{ "score": 100 }` to `{ "score": 9999 }`
- Hacker sends modified payload with old signature
- Server hashes new payload (`9999`)
- Server verifies signature against new hash
- ❌ **Signature doesn't match → Request rejected**

**Status:** ✅ **CORRECT** - Payload integrity is verified cryptographically.

---

### 3. Replay Protection: Counter Validation ✅ **CORRECT**

**Required Flow:**
1. Every signature increments hardware counter (1, 2, 3...)
2. Counter is embedded in signed assertion
3. Server stores `last_counter` in database
4. Server checks: `Incoming Counter > Stored Counter`
5. If not, reject as replay attack

**Our Implementation:**

**Client Side:**
- ✅ Apple's Secure Enclave automatically increments counter on each `generateAssertion()` call
- ✅ Counter is embedded in the assertion (handled by Apple)

**Server Side (`attestation-server/src/index.ts`):**
```typescript
// 1. Verify assertion (extracts counter from assertion)
const result = verifyAssertion({
  assertion: Buffer.from(body.assertion_base64, 'base64'),
  payload: payloadBuffer,
  publicKey: publicKeyPem,
  bundleIdentifier: BUNDLE_IDENTIFIER,
  teamIdentifier: TEAM_IDENTIFIER,
  signCount: body.last_counter // Stored counter from database
});

// 2. Validate counter increment
if (result.signCount <= body.last_counter) {
  console.error(`❌ Counter validation failed!`);
  console.error(`❌ Last counter: ${body.last_counter}, New counter: ${result.signCount}`);
  return res.status(403).json({
    valid: false,
    error: 'counter_validation_failed',
    message: 'Counter validation failed. Possible replay attack.'
  });
}

// 3. Update counter in database
// (Supabase updates it after successful verification)
```

**Attack Scenario:**
- Legit Request: Client sends `Counter: 5`. Server saves `5`. ✅ Success.
- Hacker Replay: Hacker re-sends exact same packet with `Counter: 5`
- Server Check: `Incoming Counter (5) > Stored Counter (5)`? ❌ **No**
- Result: ❌ **Request rejected as replay attack**

**Status:** ✅ **CORRECT** - Replay attacks are prevented by counter validation.

---

### 4. Hardware Cloning Protection ✅ **CORRECT**

**Required:** Private key is fused into specific physical silicon, cannot be copied.

**Our Implementation:**
- ✅ Uses Apple's Secure Enclave (hardware security)
- ✅ Private key is hardware-bound
- ✅ Cannot be extracted or copied to another device
- ✅ This is Apple's hardware security, not our code

**Status:** ✅ **CORRECT** - Handled by Apple's hardware.

---

### 5. Public Key Security ✅ **CORRECT**

**Required:** Public key must come from trusted server (verified during attestation), not from client.

**Our Implementation:**

**Attestation (Registration):**
- ✅ Fly.io verifies attestation (Apple Root CA, Bundle ID, Team ID)
- ✅ Fly.io extracts public key from verified attestation
- ✅ Supabase stores public key in database

**Assertion (Request Signing):**
- ✅ Supabase looks up public key from database (not from client)
- ✅ Supabase passes public key to Fly.io (trusted server → trusted server)
- ✅ Client never sends public key during assertion

**Attack Scenario:**
- Hacker tries to send their own public key
- ❌ **Server ignores it** - uses stored key from database
- Hacker's signature won't verify against stored key
- ❌ **Request rejected**

**Status:** ✅ **CORRECT** - Public key comes from trusted server storage.

---

## 📊 Security Flow Summary

| Security Feature | Required | Our Implementation | Status |
|-----------------|----------|-------------------|--------|
| **Private Key in Secure Enclave** | ✅ | Uses Apple's DCAppAttestService | ✅ **CORRECT** |
| **Payload Integrity (Hash + Sign)** | ✅ | SHA256 hash + ECDSA signature verification | ✅ **CORRECT** |
| **Replay Protection (Counter)** | ✅ | Counter validation: `new > last` | ✅ **CORRECT** |
| **Hardware Cloning Protection** | ✅ | Apple Secure Enclave (hardware-bound) | ✅ **CORRECT** |
| **Public Key from Trusted Source** | ✅ | Stored in Supabase, not from client | ✅ **CORRECT** |

---

## ✅ Conclusion

**Yes, we are implementing the security flow correctly!**

All four security guarantees are in place:

1. ✅ **Private key never leaves Secure Enclave** (Apple's hardware)
2. ✅ **Payload integrity verified** (hash + signature check)
3. ✅ **Replay attacks prevented** (counter validation)
4. ✅ **Hardware cloning impossible** (Apple's hardware security)

**What App Attest DOES NOT prevent:**
- ✅ We understand: App Attest proves "genuine app on genuine device"
- ✅ We understand: It does NOT prove "user is behaving honestly"
- ✅ We understand: Rate limiting/behavioral analysis needed for bot detection

**Our implementation correctly follows the security flow described in the document.**

