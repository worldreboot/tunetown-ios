# AppsFlyer Referral System - Testing Checklist

## 🔍 Pre-Testing Setup

### 1. Build Configuration ✅/❌

- [ ] **Resolve Build Errors**: Ensure `AppDelegate.swift` and `AppsFlyerService.swift` are in the build target
  - In Xcode: Select each file → File Inspector → "Target Membership" → Check "TuneTown"
  - Clean build folder (⇧⌘K) and rebuild

- [ ] **AppsFlyer SDK Installed**: Verify AppsFlyer framework is linked
  - Check Podfile includes `pod 'AppsFlyerFramework'`
  - Run `pod install` if needed
  - Open `TuneTown.xcworkspace` (not `.xcodeproj`)

- [ ] **Info.plist Configuration**: Verify `NSUserTrackingUsageDescription` is present
  - ✅ Already confirmed in `TuneTown/Info.plist` (line 45-46)

---

## 🧪 Testing Scenarios

### Test 1: ATT Prompt on Authentication ✅

**Objective**: Verify ATT prompt appears and AppsFlyer starts correctly

**Steps**:
1. Launch app on a **real iOS device** (ATT doesn't work in simulator properly)
2. Sign up or log in as a new user
3. **Expected**: ATT permission prompt appears
4. Tap "Ask App Not to Track" (test denial path)
5. Check console logs:
   - Should see: `⚠️ [IDFAService] Tracking authorization denied`
   - Should see: `✅ [AppsFlyerService] AppsFlyer SDK started` (still works, just uses probabilistic)

**Repeat** with "Allow" to test authorized path

**Success Criteria**:
- ✅ ATT prompt appears after authentication
- ✅ AppsFlyer starts after ATT response
- ✅ Console shows appropriate logs

---

### Test 2: Generate Invite Link ✅

**Objective**: Verify invite link generation works

**Steps**:
1. Log in as User A
2. Navigate to Profile/Settings → Find "Invite Friends" button
3. Tap "Share Invite"
4. Check console logs:
   - Should see: `🔗 [AppsFlyerService] Generated invite link...`
   - Should see: `📤 [AppsFlyerService] Invite shared...`

**Expected Behavior**:
- ✅ Share sheet appears
- ✅ Link is generated (either OneLink if configured, or manual URL)
- ✅ Console shows invite link generation event

**Success Criteria**:
- ✅ Share sheet opens
- ✅ Link is present in share sheet
- ✅ Events logged to AppsFlyer

---

### Test 3: New Install via Invite Link (Full Flow) ✅

**Objective**: Test complete referral flow from invite to sign-up

**Setup**:
1. User A generates invite link (from Test 2)
2. Send link to User B (SMS, email, or copy link)

**Steps** (on User B's device):
1. **User B clicks invite link**
2. **User B installs app from App Store**
3. **User B launches app** (first launch)
   - Check console: Should see `✅ [AppsFlyerService] Conversion data received`
   - Check console: Should see `🎯 [AppsFlyerService] AppsFlyer attribution detected invite referral`
   - Check console: Should see `✅ [AppsFlyerService] Referrer ID stored`

4. **User B signs up**
   - ATT prompt appears
   - After authentication, check console:
     - Should see: `🎯 [InviteTrackingService] Processing AppsFlyer referral securely`
     - Should see: `✅ [InviteTrackingService] Secure referral created via edge function`

5. **Verify in Database**:
   - Query `referrals` table: Should see row with User A's ID as `referrer_user_id` and User B's ID as `referred_user_id`

**Success Criteria**:
- ✅ Attribution data received on first launch
- ✅ Referrer ID stored in UserDefaults
- ✅ Referral created in database after sign-up
- ✅ Both users can see invite count (User A's count increased)

---

### Test 4: Organic Install (No Referral) ✅

**Objective**: Verify organic installs don't create false referrals

**Steps**:
1. Install app directly from App Store (no invite link)
2. Sign up
3. Check console:
   - Should see: `📱 [AppsFlyerService] Organic install - no referral attribution`
   - Should NOT see referral processing logs

4. Verify in Database:
   - Should NOT see referral row for this user

**Success Criteria**:
- ✅ Organic installs are detected correctly
- ✅ No referral stored for organic installs
- ✅ Console shows "Organic install" message

---

### Test 5: Existing User Clicks Invite Link ✅

**Objective**: Test direct deep linking (user already has app installed)

**Steps**:
1. User B already has app installed and is logged in
2. User A sends invite link to User B
3. User B clicks link
4. Check console:
   - Should see: `🔗 [AppsFlyerService] Deep link attribution data (Direct/Deferred)`
   - Should see: `🎯 [AppsFlyerService] Referrer ID from deep link`
   - Should see: `✅ [AppsFlyerService] User logged in - processing referral immediately`

5. Verify in Database:
   - Referral should be created immediately (not waiting for sign-up)

**Success Criteria**:
- ✅ Direct deep link handled correctly
- ✅ Referral processed immediately for logged-in users
- ✅ Database shows referral row

---

### Test 6: Self-Referral Prevention ✅

**Objective**: Verify users can't refer themselves

**Steps**:
1. User A generates invite link
2. User A clicks their own invite link
3. User A signs up (or is already signed up)
4. Check console:
   - Should see: `⚠️ [InviteTrackingService] Self-referral detected, ignoring`
   - OR: Should see error from edge function about self-referral

5. Verify in Database:
   - Should NOT see referral row with same user ID for referrer and referred

**Success Criteria**:
- ✅ Self-referrals are prevented
- ✅ No database row created for self-referrals
- ✅ Appropriate error messages logged

---

## 🐛 Debugging Tips

### Check Attribution Data

**Console Logs to Watch For**:
```
✅ [AppsFlyerService] Conversion data received:
   Status: Non-organic
   Media Source: ...
   Campaign: ...
🎯 [AppsFlyerService] AppsFlyer attribution detected invite referral - Referrer ID: <uuid>
✅ [AppsFlyerService] Referrer ID stored from AppsFlyer attribution data
```

### Common Issues

1. **ATT Prompt Not Appearing**:
   - ✅ Check Info.plist has `NSUserTrackingUsageDescription`
   - ✅ Test on real device (not simulator)
   - ✅ Check if user previously denied (can't show again)

2. **Attribution Not Received**:
   - ✅ Verify AppsFlyer SDK initialized (`AppsFlyerService.shared.initialize()`)
   - ✅ Check AppsFlyer Dev Key is correct
   - ✅ Verify invite link was clicked before install

3. **Referral Not Created**:
   - ✅ Check Supabase edge function is deployed
   - ✅ Check console for edge function errors
   - ✅ Verify user is authenticated when processing referral

4. **OneLink Helper Returns nil**:
   - ⚠️ This is expected if OneLink template not configured
   - ✅ Should fallback to manual URL generation
   - ✅ Manual URLs work fine for testing

---

## ✅ Ready to Test Checklist

### Code Readiness
- [x] Non-organic check implemented correctly ✅
- [x] AppsFlyerShareInviteHelper implemented ✅
- [x] ATT request implemented ✅
- [x] Backend edge function exists ✅
- [x] ProfileViewComponents syntax fixed ✅

### Build Readiness
- [ ] Build errors resolved (AppDelegate/AppsFlyerService in target)
- [ ] AppsFlyer framework installed
- [ ] App builds successfully

### Environment Readiness
- [ ] Test device ready (real iOS device for ATT)
- [ ] Two test accounts ready (User A = referrer, User B = receiver)
- [ ] Database access to verify referrals table

---

## 🎯 Quick Test Command

Once app is running, you can verify setup by checking console for:

```bash
# Should see on app launch:
✅ [AppsFlyerService] AppsFlyer SDK initialized
✅ [AppsFlyerService] AppsFlyer SDK started

# Should see when sharing invite:
🔗 [AppsFlyerService] Generated invite link for user: <uuid>
📤 [AppsFlyerService] Invite shared by user: <uuid> via share_sheet

# Should see on new install:
✅ [AppsFlyerService] Conversion data received:
🎯 [AppsFlyerService] AppsFlyer attribution detected invite referral
```

---

## 📋 Summary

**Ready to Test?** ⚠️ **Almost**

**Blockers**:
1. ⚠️ Build errors need to be resolved (target membership)
2. ⚠️ AppsFlyer framework must be installed

**Once Above Fixed**: ✅ **YES, ready to test!**

**Recommended Test Order**:
1. Test 1: ATT Prompt (verify basics work)
2. Test 2: Generate Invite Link (verify link generation)
3. Test 4: Organic Install (verify no false positives)
4. Test 3: Full Referral Flow (main feature)
5. Test 5: Existing User (edge case)
6. Test 6: Self-Referral (edge case)

