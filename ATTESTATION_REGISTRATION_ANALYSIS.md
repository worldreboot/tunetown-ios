# App Attestation Registration Logic Analysis

## ✅ What's Correctly Implemented

### 1. Error Handling - Scenario B (iCloud Restore) ✅
**Location:** `AttestationService.swift` - `signRequest()` method (lines 216-234)

```swift
do {
    assertion = try await service.generateAssertion(keyId, clientDataHash: clientDataHash)
} catch {
    let nsError = error as NSError
    if nsError.domain == DCError.errorDomain && nsError.code == DCError.invalidKey.rawValue {
        // ✅ CORRECT: Clears stale key
        UserDefaults.standard.removeObject(forKey: keyIdParams)
        // ✅ CORRECT: Throws specific error for self-healing
        throw NSError(domain: "AttestationService", code: 410, ...)
    }
}
```

**Status:** ✅ **CORRECT** - Handles iCloud restore scenario properly

---

### 2. Error Handling - Scenario C (Server Revocation) ✅
**Location:** `RhythmGameService.swift` - `submitRun()` method (lines 394-439)

```swift
if let errorCode = errorData.error,
   (errorCode == "device_not_registered" || errorCode == "attestation_verification_failed") {
    // ✅ CORRECT: Clears key
    UserDefaults.standard.removeObject(forKey: "TuneTown_Attestation_KeyID")
    // ✅ CORRECT: Re-registers
    try await AttestationService.shared.registerDevice(userId: userId)
    // ✅ CORRECT: Retries request
    return try await submitRun(..., isRetry: true)
}
```

**Status:** ✅ **CORRECT** - Handles server revocation scenario properly

---

### 3. Error Handling - Client-Side Stale Key ✅
**Location:** `RhythmGameView.swift` - `submitScore()` method (lines 749-774)

```swift
let isStaleKey = (nsError.domain == "AttestationService" && nsError.code == 410) ||
                 (nsError.domain == "com.apple.devicecheck.error" && nsError.code == 3)

if isStaleKey {
    // ✅ CORRECT: Re-registers and retries
    try await AttestationService.shared.registerDevice(userId: userId)
    await submitScore()
}
```

**Status:** ✅ **CORRECT** - Handles client-side stale key errors properly

---

## ❌ What's Incorrectly Implemented

### 1. App Startup Registration - ALWAYS REGISTERS ❌
**Location:** `ContentView.swift` - `checkSession()` method (lines 145-154)

**Current Code:**
```swift
// Register device for App Attestation (non-blocking)
Task {
    do {
        try await AttestationService.shared.registerDevice(userId: userId)
        // ...
    }
}
```

**Problem:** 
- ❌ Calls `registerDevice()` on **EVERY** app startup
- ❌ Doesn't check if key already exists in UserDefaults
- ❌ This causes unnecessary server load and potential rate limiting

**Recommended Behavior:**
```swift
// Only register if no key exists (happy path - 99% of the time)
if UserDefaults.standard.string(forKey: "TuneTown_Attestation_KeyID") == nil {
    Task {
        try await AttestationService.shared.registerDevice(userId: userId)
    }
}
// If key exists, do nothing - proceed to app
```

**Status:** ❌ **NEEDS FIX** - Should check for existing key first

---

### 2. registerDevice() - Always Proceeds ❌
**Location:** `AttestationService.swift` - `registerDevice()` method (lines 45-180)

**Current Code:**
```swift
// Check if we have a local key ID
// If we do, we'll still proceed with registration - the server will update the existing key
if let existingKeyId = UserDefaults.standard.string(forKey: keyIdParams) {
    print("🔐 [AttestationService] Found local Key ID: \(existingKeyId)")
    print("🔐 [AttestationService] Proceeding with registration (server will update if key exists)")
}

// Get or generate Key ID
let keyId = try await getKeyId() // This will return existing key if found
// ... proceeds with registration
```

**Problem:**
- ❌ Always proceeds with registration even if key exists
- ❌ Comment says "server will handle duplicates gracefully" but this is inefficient
- ❌ Should skip registration if key exists (happy path)

**Status:** ❌ **NEEDS FIX** - Should skip registration if key already exists

---

## 🔧 Recommended Fixes

### Fix 1: Update ContentView.swift

**Change from:**
```swift
// Register device for App Attestation (non-blocking)
Task {
    do {
        try await AttestationService.shared.registerDevice(userId: userId)
        print("✅ [ContentView] Device registered for App Attestation")
    } catch {
        print("⚠️ [ContentView] Device registration failed: \(error)")
    }
}
```

**Change to:**
```swift
// Register device for App Attestation ONLY if no key exists (happy path)
// Error handling will catch edge cases (iCloud restore, server revocation)
if UserDefaults.standard.string(forKey: "TuneTown_Attestation_KeyID") == nil {
    Task {
        do {
            try await AttestationService.shared.registerDevice(userId: userId)
            print("✅ [ContentView] Device registered for App Attestation")
        } catch {
            // Log but don't block - registration can fail on simulators
            print("⚠️ [ContentView] Device registration failed (OK on simulator): \(error)")
        }
    }
} else {
    print("🔐 [ContentView] Device key exists - skipping registration (happy path)")
}
```

---

### Fix 2: Update AttestationService.registerDevice()

**Add early exit for happy path:**
```swift
func registerDevice(userId: String) async throws {
    guard service.isSupported else {
        print("⚠️ [AttestationService] App Attestation not supported (likely simulator) - skipping registration")
        return
    }
    
    // HAPPY PATH: If key already exists, skip registration
    // Error handling in signRequest() will catch edge cases (iCloud restore, etc.)
    if UserDefaults.standard.string(forKey: keyIdParams) != nil {
        print("🔐 [AttestationService] Key ID already exists - skipping registration (happy path)")
        print("🔐 [AttestationService] Registration will only occur if key becomes invalid (handled by error recovery)")
        return
    }
    
    // Only proceed if no key exists (fresh install scenario)
    print("🔐 [AttestationService] No existing key found - starting device registration for user: \(userId)")
    
    // ... rest of registration logic
}
```

---

## 📊 Summary

| Scenario | Current Behavior | Recommended Behavior | Status |
|----------|-----------------|---------------------|--------|
| **Happy Path (99%)** | ❌ Registers on every startup | ✅ Skip if key exists | **NEEDS FIX** |
| **Fresh Install** | ✅ Registers | ✅ Registers | ✅ Correct |
| **iCloud Restore** | ✅ Handles via error | ✅ Handles via error | ✅ Correct |
| **Server Revocation** | ✅ Handles via error | ✅ Handles via error | ✅ Correct |

---

## ✅ What to Change

1. **ContentView.swift** - Add check for existing key before registering
2. **AttestationService.registerDevice()** - Add early exit if key exists

**Result:** 
- ✅ No unnecessary registrations on app startup
- ✅ Better user experience (faster app launch)
- ✅ Reduced server load
- ✅ Avoids Apple rate limiting
- ✅ Error handling still catches all edge cases

