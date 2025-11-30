# AppsFlyer Backend Setup - Complete ✅

## What Was Set Up

### 1. Database Table: `referrals`
The `referrals` table already existed and is properly configured:

**Structure:**
- `id` (bigint) - Primary key
- `referrer_user_id` (uuid) - The person who invited
- `referred_user_id` (uuid, UNIQUE) - The person who was invited (unique ensures one referral per user)
- `source_pending_install_id` (bigint, nullable) - Optional, not used for AppsFlyer-only tracking
- `attributed_at` (timestamptz) - When AppsFlyer attributed the referral

**Constraints:**
- ✅ Unique constraint on `referred_user_id` - prevents duplicate referrals
- ✅ Foreign keys to `profiles` table for both referrer and referred user
- ✅ RLS (Row Level Security) enabled

### 2. RLS Policies

**Existing Policies:**
- ✅ "Service role can manage referrals" - allows service_role full access
- ✅ "Users can view own referrals" - users can SELECT if they're the referrer or referred user

**New Policy Added:**
- ✅ "Users can insert own referral" - allows authenticated users to insert referrals where:
  - `referred_user_id = auth.uid()` (they are the referred user)
  - `referrer_user_id != auth.uid()` (prevents self-referrals)
  - `referrer_user_id IS NOT NULL` (referrer must exist)

### 3. Database Indexes

**Created for Performance:**
- ✅ `idx_referrals_referrer_user_id` - Fast queries for invite counts
- ✅ `idx_referrals_referred_user_id` - Fast lookup by referred user

### 4. Table Comments

Added documentation comments explaining:
- ✅ Table purpose (AppsFlyer attribution tracking)
- ✅ Column purposes
- ✅ Backward compatibility note for `source_pending_install_id`

## How It Works

### When User Signs Up/Logs In

1. **AppsFlyer Attribution Check**
   - iOS app checks `UserDefaults` for `pending_referrer_id`
   - This was stored when AppsFlyer attribution data was received

2. **Insert Referral Record**
   - App calls `InviteTrackingService.processInviteReferral()`
   - Service inserts into `referrals` table:
     ```swift
     ReferralInsert(
         referrer_user_id: referrerId,    // From AppsFlyer attribution
         referred_user_id: currentUserId, // The new user
         attributed_at: Date()            // When AppsFlyer attributed
     )
     ```

3. **Database Validation**
   - RLS policy ensures user can only insert their own referral
   - Unique constraint prevents duplicate referrals
   - Foreign keys ensure referrer exists in profiles

### Querying Invite Counts

**Simple Query:**
```sql
SELECT COUNT(*) 
FROM referrals 
WHERE referrer_user_id = 'USER_ID';
```

The index on `referrer_user_id` makes this query fast.

## Security Features

✅ **RLS Enabled** - Row-level security protects data  
✅ **Self-Referral Prevention** - Policy prevents users from referring themselves  
✅ **Unique Constraint** - Each user can only be referred once  
✅ **Foreign Key Validation** - Ensures referrer exists before creating referral  
✅ **Authenticated Only** - Only authenticated users can insert referrals  

## Verification

All checks passed:
- ✅ Table exists
- ✅ RLS enabled  
- ✅ Insert policy exists
- ✅ Referrer index exists
- ✅ Referred index exists

## Next Steps

1. **Test the Integration**
   - Generate an invite link
   - Install app on test device via the link
   - Sign up/log in
   - Verify referral is recorded in database

2. **Monitor in AppsFlyer Dashboard**
   - Check for `invite_shared` events
   - Check for `invite_accepted` events
   - Verify attribution data

3. **Query Database**
   ```sql
   -- See all referrals
   SELECT * FROM referrals ORDER BY attributed_at DESC;
   
   -- Get invite count for a user
   SELECT COUNT(*) FROM referrals WHERE referrer_user_id = 'USER_ID';
   
   -- Get all users invited by someone
   SELECT referred_user_id, attributed_at 
   FROM referrals 
   WHERE referrer_user_id = 'USER_ID'
   ORDER BY attributed_at DESC;
   ```

## Database Schema Reference

```sql
CREATE TABLE public.referrals (
    id bigint PRIMARY KEY DEFAULT nextval('referrals_id_seq'),
    referrer_user_id uuid NOT NULL REFERENCES profiles(id),
    referred_user_id uuid NOT NULL UNIQUE REFERENCES profiles(id),
    source_pending_install_id bigint REFERENCES pending_installs(id),
    attributed_at timestamptz NOT NULL DEFAULT now()
);

-- Indexes
CREATE INDEX idx_referrals_referrer_user_id ON referrals(referrer_user_id);
CREATE INDEX idx_referrals_referred_user_id ON referrals(referred_user_id);
```

## Migration Applied

Migration name: `setup_appsflyer_referral_tracking`

This migration:
- ✅ Added INSERT RLS policy for authenticated users
- ✅ Created performance indexes
- ✅ Added documentation comments

The backend is now fully configured for AppsFlyer-only referral tracking! 🎉

