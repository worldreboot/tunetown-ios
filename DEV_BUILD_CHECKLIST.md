# Local iOS Development Build - App Attestation Checklist

## ✅ What Will Work

### On Simulator:
- ✅ App will run normally
- ✅ `AttestationService.isSupported` will return `false`
- ✅ Registration will be skipped (returns early)
- ✅ Score submission will use "SIMULATOR" values
- ✅ Backend will skip attestation verification (allows submission)

**Result:** App works on simulator, but attestation verification is bypassed.

---

### On Real iOS Device (Development Build):
- ⚠️ **Requires proper setup** (see below)
- ✅ App Attestation capability enabled in entitlements
- ✅ Backend functions deployed and ready
- ✅ All code integrated

**Result:** Will work once properly configured.

---

## ⚠️ Critical Requirements for Real Devices

### 1. ✅ Entitlements File Updated
**File:** `TuneTown/TuneTown.entitlements`
- ✅ **Added:** `com.apple.developer.devicecheck.app-attest` capability

### 2. ⚠️ Apple Developer Account Setup

**Required Steps:**
1. **Enable App Attestation in Apple Developer Portal:**
   - Go to [developer.apple.com](https://developer.apple.com)
   - Navigate to Certificates, Identifiers & Profiles
   - Select your App ID (`com.liglius.tunetown`)
   - Enable "App Attest" capability
   - Save changes

2. **Regenerate Provisioning Profiles:**
   - After enabling the capability, regenerate your provisioning profiles
   - Or let Xcode automatically manage it (if using automatic signing)

### 3. ⚠️ Build Configuration

**In Xcode:**
- Ensure your Development Team is set (currently: `9QB979GJ6G`)
- Use Automatic Signing (recommended) - Xcode will handle profile updates
- Or manually select a provisioning profile that includes App Attest capability

---

## 🧪 Testing on Local Development Build

### Simulator (Will Work Immediately)
```swift
// AttestationService detects simulator
if !service.isSupported {
    // Returns "SIMULATOR" values
    // Backend skips verification
}
```

### Real Device (Requires Setup Above)

**First Run:**
1. App launches → `ContentView.checkSession()` runs
2. Device registration attempts
3. If entitlement missing → Will fail silently (logged but doesn't crash)
4. Score submission works (backend allows without attestation during migration)

**After Entitlement Enabled:**
1. App launches → Device registration succeeds
2. Public key stored in database
3. Score submissions include attestation
4. Backend verifies signatures

---

## 🔍 How to Verify It's Working

### On Simulator:
Check logs for:
```
⚠️ [AttestationService] App Attestation not supported - returning simulator values
⚠️ Simulator detected - skipping attestation verification
```

### On Real Device (After Setup):
Check logs for:
```
🔐 [AttestationService] Starting device registration for user: ...
✅ [AttestationService] Device registered successfully
🔐 [RhythmGameView] Signing run data for App Attestation...
✅ [RhythmGameService] Score submitted successfully with App Attestation
```

---

## ✅ Current Status

**Code:** ✅ 100% Complete
- ✅ All integration done
- ✅ Simulator handling implemented
- ✅ Backend deployed

**Configuration:** ⚠️ Needs Setup
- ✅ Entitlements file updated (just added)
- ⚠️ **Need to enable in Apple Developer Portal**
- ⚠️ **Need to regenerate/update provisioning profiles**

---

## 📋 Quick Setup Steps

1. ✅ **Entitlements updated** (just done)
2. ⏳ **Go to Apple Developer Portal:**
   - https://developer.apple.com/account/resources/identifiers/list
   - Find `com.liglius.tunetown`
   - Enable "App Attest" capability
   - Save

3. ⏳ **In Xcode:**
   - Clean build folder (Cmd+Shift+K)
   - Product → Clean Build Folder
   - Xcode will auto-update provisioning profile if using automatic signing
   - Or manually download updated profile

4. ⏳ **Build and Run:**
   - Build for real device (not simulator)
   - Check logs for attestation success

---

## 🎯 Summary

**Will it work?**
- ✅ **Simulator:** Yes, works immediately (bypasses attestation)
- ⚠️ **Real Device:** Works after enabling in Apple Developer Portal

**What happens if entitlement isn't enabled?**
- App won't crash
- Registration will fail (logged but silent)
- Score submissions work (backend allows during migration)
- No attestation verification happens

**After enabling entitlement:**
- Full attestation flow works
- Cryptographic verification active
- Maximum security enabled

**The code is ready - you just need to enable the capability in Apple Developer Portal!** 🚀

