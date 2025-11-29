# Portal Message Explained: "Modify App Capabilities"

## The Message

```
"Adding or removing any capabilities will invalidate any provisioning profiles 
that include this App ID and they must be regenerated for future use."
```

## What It Means

When you enable (add) or disable (remove) a capability in Apple Developer Portal:

1. ✅ **Your App ID gets updated** - The capability is now part of your App ID
2. ⚠️ **ALL old provisioning profiles become INVALID** - Any profile that uses this App ID is now outdated
3. 🔄 **You MUST regenerate provisioning profiles** - Xcode needs to download/create new profiles with the updated capabilities

---

## Why You're Getting the Build Error

1. You enabled App Attest capability in the portal
2. This invalidated your existing provisioning profile
3. Xcode is still trying to use the **old, invalid profile**
4. That's why you get: *"Provisioning profile doesn't include the com.apple.developer.devicecheck.app-attest entitlement"*

---

## What You Should Do

### Step 1: In the Portal
1. **Click "Confirm"** in the modal dialog
   - This saves your changes and invalidates old profiles (this is expected!)
2. **Wait 1-2 minutes** for Apple's servers to process the change

### Step 2: In Xcode
**Force Xcode to regenerate the provisioning profile:**

1. **Go to Signing & Capabilities tab**
2. **Uncheck "Automatically manage signing"**
   - Wait 2 seconds
3. **Re-check "Automatically manage signing"**
   - Xcode will fetch a NEW profile with App Attest capability
4. **Click "Try Again"** or wait for Xcode to finish
5. **Build** (`⌘ + B`)

---

## The Process

**Before enabling capability:**
```
App ID: com.liglius.tunetown (no App Attest)
↓
Provisioning Profile: Uses App ID (no App Attest)
↓
Xcode: Uses Provisioning Profile (no App Attest)
↓
Build: ✅ Works (but no App Attest)
```

**After enabling capability:**
```
App ID: com.liglius.tunetown (WITH App Attest) ← You just did this
↓
Old Provisioning Profile: ❌ INVALID (doesn't match new App ID)
↓
Xcode: Still using old profile ← This is the problem!
↓
Build: ❌ Fails ("doesn't include entitlement")
```

**After regenerating profile:**
```
App ID: com.liglius.tunetown (WITH App Attest)
↓
New Provisioning Profile: ✅ Valid (includes App Attest) ← Need to regenerate
↓
Xcode: Uses new profile (with App Attest)
↓
Build: ✅ Works with App Attest!
```

---

## Important Notes

### ✅ Safe to Click "Confirm"

This modal is just **warning** you that:
- Old profiles will stop working
- You'll need to regenerate profiles
- This is **normal and expected**

It's not an error - it's Apple telling you what will happen.

### ⏱ Timing

1. Click "Confirm" in portal
2. Wait **1-2 minutes** for Apple's servers to update
3. Then refresh provisioning profile in Xcode
4. Build should work!

### 🔄 Every Time You Change Capabilities

This will happen **every time** you:
- Add a capability
- Remove a capability

So you'll need to regenerate profiles each time. This is normal!

---

## Summary

**The Message:** "Your provisioning profiles will be invalidated"

**Translation:** "Your old profiles won't work anymore, you need new ones"

**What to Do:**
1. ✅ Click "Confirm" (it's safe!)
2. ⏱ Wait 1-2 minutes
3. 🔄 Regenerate profile in Xcode (uncheck/recheck signing)
4. ✅ Build should work!

---

## Quick Action Items

- [ ] Click "Confirm" in the portal modal
- [ ] Wait 1-2 minutes
- [ ] Go to Xcode Signing & Capabilities tab
- [ ] Uncheck "Automatically manage signing"
- [ ] Re-check "Automatically manage signing"
- [ ] Click "Try Again" in error message
- [ ] Build (`⌘ + B`)

---

**Bottom line:** This message is normal! Click "Confirm" and then regenerate your provisioning profile in Xcode.

