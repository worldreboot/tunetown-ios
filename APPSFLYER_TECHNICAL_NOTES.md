# AppsFlyer Technical Implementation Notes

## 🔍 Critical Technical Corrections

### 1. Probabilistic Modeling (IP Matching) - Required

**Reality Check:** AppsFlyer **MUST** use probabilistic modeling (IP + device fingerprinting) for iOS attribution.

**Why:**
- iOS 14.5+ ATT framework: ~90%+ of users don't share IDFA
- AppsFlyer uses probabilistic modeling internally to attribute installs
- This is AppsFlyer's backend mechanism, not something we implement

**Action Required:**
- ✅ **ENSURE "Probabilistic Modeling" is ENABLED** in AppsFlyer dashboard
- ❌ **DO NOT disable it** - if disabled, deferred deep linking fails for ~95% of iOS users
- Result of disabling: Install shows as "Organic", `referrerId` missing from attribution

**Myth vs Reality:**
- ❌ Myth: "We don't use IP matching"
- ✅ Reality: "We don't implement custom IP matching, but AppsFlyer uses it internally"

---

### 2. Legacy vs Modern API

**Current Implementation:** Using `onConversionDataSuccess` (Legacy API)

**Modern Alternative:** `didResolveDeepLink` (UDL - Unified Deep Linking)

**Comparison:**

| Feature | Legacy (`onConversionDataSuccess`) | Modern (`didResolveDeepLink`) |
|---------|-----------------------------------|-------------------------------|
| Speed | Slower (waits for network call) | Faster (immediate) |
| Separation | Mixes attribution + deep linking | Separates deep linking from attribution |
| Status | Still works, but deprecated | Recommended by AppsFlyer |
| Complexity | Simple | Slightly more complex |

**Recommendation:**
- ✅ Current implementation (legacy) is fine for indie apps
- ⚠️ If starting fresh, consider UDL (`didResolveDeepLink`)
- 📝 Code includes commented-out UDL implementation for future migration

**Migration Path:**
1. Add `AppsFlyerDeepLinkDelegate` protocol
2. Implement `didResolveDeepLink` callback
3. Keep legacy handlers for backward compatibility
4. Test thoroughly before removing legacy code

---

### 3. Parameter Placement (Best Practices)

**Problem:** Custom parameters in URLs can get lost in deferred deep linking

**Solution:** Use AppsFlyer-standard parameters

#### ✅ Recommended Format:
```
https://tune64.app/invite?deep_link_value={userId}&af_sub1={userId}
```

#### Parameter Priority:
1. **`deep_link_value`** (Primary)
   - AppsFlyer's standard deep link parameter
   - Reliably survives deferred deep linking
   - First place to check when extracting referrer ID

2. **`af_sub1`** (Backup)
   - Custom parameter slot (reporting-friendly)
   - Reliable backup if `deep_link_value` fails
   - Second place to check when extracting referrer ID

3. **Legacy `referrerId`** (Backward Compatibility)
   - Old format, still supported
   - May get stripped in some deferred scenarios
   - Third place to check when extracting referrer ID

#### ✅ Current Implementation:
- Link generation uses: `deep_link_value` + `af_sub1`
- Extraction checks: `deep_link_value` → `af_sub1` → legacy `referrerId`

---

### 4. Existing User Scenario (Critical Fix)

**Problem:** `onConversionDataSuccess` only fires for **new installs**

**Scenario:** User B already has app installed, clicks User A's invite link

**What Happens:**
- iOS opens app directly (no install)
- `onConversionDataSuccess` doesn't fire (or returns cached attribution)
- Referral is lost ❌

**Solution:** Implement `onAppOpenAttribution` handler

**Current Status:** ✅ **FIXED**
- `onAppOpenAttribution` implemented
- Extracts referrer ID from deep link
- Stores in UserDefaults
- **Immediately processes if user already logged in**
- Falls back to processing on sign-up if user not logged in

**Code:**
```swift
func onAppOpenAttribution(_ attributionData: [AnyHashable : Any]) {
    if let referrerId = extractReferrerId(from: attributionData) {
        UserDefaults.standard.set(referrerId, forKey: "pending_referrer_id")
        
        // ✅ Process immediately if logged in
        if userIsLoggedIn {
            processReferralIfLoggedIn(userId: currentUserId)
        }
    }
}
```

---

## 🎯 Implementation Checklist

### ✅ Completed:
- [x] Invite link generation with `deep_link_value` + `af_sub1`
- [x] Parameter extraction with proper priority
- [x] `onConversionDataSuccess` handler (legacy, for new installs)
- [x] `onAppOpenAttribution` handler (for existing users)
- [x] Safe UserDefaults cleanup (only on success)
- [x] Server-side validation (prevents spoofing)
- [x] Immediate processing for logged-in users

### 📋 Future Enhancements (Optional):
- [ ] Migrate to UDL (`didResolveDeepLink`)
- [ ] Add OneLink template configuration
- [ ] Enhanced analytics for deep link performance
- [ ] A/B testing for different link formats

---

## 📊 Testing Checklist

### Test Scenarios:

1. **New Install (Deferred Deep Link)**
   - ✅ Click invite link → Install app → Verify attribution received
   - ✅ Check `deep_link_value` contains referrer ID
   - ✅ Verify referral processed on sign-up

2. **Existing User (Direct Deep Link)**
   - ✅ Click invite link while app installed → Verify `onAppOpenAttribution` fires
   - ✅ Check referral processed immediately if logged in
   - ✅ Check referral stored if not logged in

3. **Probabilistic Modeling**
   - ✅ Ensure enabled in AppsFlyer dashboard
   - ✅ Test with IDFA disabled (Settings → Privacy → Tracking)
   - ✅ Verify attribution still works (uses probabilistic matching)

4. **Parameter Extraction**
   - ✅ Test with `deep_link_value` only
   - ✅ Test with `af_sub1` only
   - ✅ Test with legacy `referrerId`
   - ✅ Test with multiple parameters (should use `deep_link_value`)

---

## ⚠️ Common Pitfalls

1. **Disabling Probabilistic Modeling**
   - ❌ Don't do it - breaks iOS attribution for 90%+ of users

2. **Only Implementing `onConversionDataSuccess`**
   - ❌ Misses referrals for existing users
   - ✅ Must also implement `onAppOpenAttribution`

3. **Using Custom URL Parameters Only**
   - ❌ Can get lost in deferred deep linking
   - ✅ Use `deep_link_value` (AppsFlyer standard)

4. **Deleting `pending_referrer_id` Before Server Response**
   - ❌ Data loss on network failure
   - ✅ Only delete after successful server response

---

## 📚 References

- [AppsFlyer Deep Linking Guide](https://dev.appsflyer.com/hc/docs/integrate-ios-sdk-reference-appsflyerlib#unified-deep-linking)
- [AppsFlyer Probabilistic Modeling](https://support.appsflyer.com/hc/en-us/articles/207447163)
- [AppsFlyer OneLink Best Practices](https://dev.appsflyer.com/hc/docs/onelink-attribution)

---

**Last Updated:** 2024  
**Status:** Production Ready ✅

