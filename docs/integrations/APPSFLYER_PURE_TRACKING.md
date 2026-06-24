# AppsFlyer-Only Invite Tracking

This system uses **AppsFlyer attribution exclusively** - no IP matching or in-house tracking logic.

## ✅ How It Works (Simplified)

### 1. User Shares Invite
- AppsFlyer-tracked link is generated with `referrerId` parameter
- Link format: `https://tune64.app/invite?referrerId={userId}`
- `invite_shared` event logged to AppsFlyer

### 2. Friend Clicks Link & Installs
- Friend clicks invite link
- AppsFlyer tracks the click and stores attribution data
- Friend installs app from App Store
- AppsFlyer SDK receives attribution data on first launch
- Referrer ID extracted from attribution and stored in `UserDefaults`

### 3. Friend Signs Up/Logs In
- When friend authenticates, `processInviteReferral()` is called
- Referrer ID from AppsFlyer attribution is retrieved
- **Direct insert into `referrals` table** (no IP matching needed)
- `invite_accepted` event logged to AppsFlyer

### 4. Viewing Invite Count
- Query `referrals` table for `referrer_user_id`
- Simple count - all referrals are "successful" (no pending state)

## 🎯 Key Advantages

✅ **No IP Matching** - AppsFlyer handles all attribution  
✅ **No `pending_installs` dependency** - Direct to `referrals` table  
✅ **100% Reliable** - Uses AppsFlyer's proven attribution system  
✅ **Simpler Code** - No complex matching logic  
✅ **Better Accuracy** - AppsFlyer attribution is more reliable than IP matching  

## 📊 Database Schema

Uses the existing `referrals` table:

```sql
referrals
├── id (primary key)
├── referrer_user_id (uuid) - The person who invited
├── referred_user_id (uuid) - The person who was invited  
├── attributed_at (timestamp) - When AppsFlyer attributed the referral
└── source_pending_install_id (nullable) - Can be null (not needed)
```

## 🔧 Implementation Details

### Referral Processing
- When AppsFlyer attribution data is received, referrer ID is stored in `UserDefaults`
- On user authentication, referral is directly inserted into `referrals` table
- No need to call `claim-install` or match IP addresses
- If duplicate referral (already exists), gracefully handled

### Invite Count
- Simple query: `SELECT COUNT(*) FROM referrals WHERE referrer_user_id = ?`
- All referrals are considered "successful" since they come from AppsFlyer attribution
- No "pending" state needed

## 🧪 Testing

1. **Generate invite link** with referrer ID
2. **Click link** on test device
3. **Install app** from App Store
4. **Check console** for "AppsFlyer attribution detected invite referral"
5. **Sign up/log in** on test device
6. **Check `referrals` table** - should have new entry
7. **Check invite count** in Settings - should show 1

## 📝 What Was Removed

❌ IP-based matching logic  
❌ `pending_installs` table queries for counting  
❌ `claim-install` function calls  
❌ Complex matching and validation logic  

## ✅ What We Use Instead

✅ AppsFlyer attribution data (single source of truth)  
✅ Direct `referrals` table inserts  
✅ Simple count queries  
✅ AppsFlyer events for analytics  

## 🚀 Result

A **much simpler, more reliable** invite tracking system that relies entirely on AppsFlyer's battle-tested attribution system. No more "dodgy in-house logic" - just clean, simple, reliable tracking.

