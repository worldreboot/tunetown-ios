# App Attestation Deployment Checklist

## ✅ What's Already Done

1. **Fly.io Attestation Service** ✅
   - Deployed at: `https://tunetown-attestation.fly.dev`
   - Stateless verification service (no storage)
   - Handles both attestation and assertion verification

2. **Code Implementation** ✅
   - iOS client (`AttestationService.swift`)
   - Supabase Edge Functions (all 3 functions implemented)
   - Database migration file created

---

## 📋 What You Need to Deploy

### 1. Database Migration ⚠️ **REQUIRED**

**File:** `tune64/supabase/migrations/20250127162111_create_user_device_keys.sql`

**Action:** Apply this migration to your Supabase database

**How to deploy:**
```bash
# Option 1: Using Supabase CLI
cd tune64
supabase db push

# Option 2: Using Supabase Dashboard
# Go to Database > Migrations > Run migration manually
# Copy/paste the SQL from the migration file
```

**What it creates:**
- `user_device_keys` table
- Indexes for performance
- RLS policies
- Auto-update triggers

---

### 2. Supabase Edge Functions ⚠️ **REQUIRED**

Deploy these 3 functions to Supabase:

#### a) `get-challenge`
**Location:** `tune64/supabase/functions/get-challenge/index.ts`

**Deploy command:**
```bash
cd tune64
supabase functions deploy get-challenge
```

#### b) `register-device`
**Location:** `tune64/supabase/functions/register-device/index.ts`

**Deploy command:**
```bash
cd tune64
supabase functions deploy register-device
```

#### c) `rhythm-game-submit-run`
**Location:** `tune64/supabase/functions/rhythm-game-submit-run/`

**Note:** This function includes a helper file `_verify_assertion.ts`

**Deploy command:**
```bash
cd tune64
supabase functions deploy rhythm-game-submit-run
```

---

### 3. Environment Variables ⚠️ **REQUIRED**

#### A) Supabase Edge Functions

Set these secrets for your Supabase Edge Functions:

```bash
# For register-device function
supabase secrets set ATTESTATION_SERVER_URL=https://tunetown-attestation.fly.dev

# Note: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, and SUPABASE_ANON_KEY
# are automatically available to all Edge Functions - no need to set manually
```

**Or via Supabase Dashboard:**
1. Go to **Project Settings** > **Edge Functions** > **Secrets**
2. Add: `ATTESTATION_SERVER_URL` = `https://tunetown-attestation.fly.dev`

#### B) Fly.io Service

Set these secrets for your Fly.io attestation service:

```bash
cd attestation-server

# Set Bundle ID (your app's Bundle Identifier)
fly secrets set BUNDLE_IDENTIFIER="com.liglius.tunetown" --app tunetown-attestation

# Set Team ID (your Apple Developer Team ID)
# CRITICAL: This must match the Team ID in your app's certificate
fly secrets set TEAM_IDENTIFIER="5X83WQBKD2" --app tunetown-attestation
```

**Verify secrets are set:**
```bash
fly secrets list --app tunetown-attestation
```

**Expected output:**
```
NAME                DIGEST                            CREATED AT
BUNDLE_IDENTIFIER   [hash]                            [timestamp]
TEAM_IDENTIFIER     [hash]                            [timestamp]
```

---

## 🧪 Verification Steps

### 1. Verify Database Migration

```sql
-- Run in Supabase SQL Editor
SELECT * FROM information_schema.tables 
WHERE table_name = 'user_device_keys';

-- Should return 1 row
```

### 2. Verify Edge Functions

```bash
# List deployed functions
supabase functions list

# Should show:
# - get-challenge
# - register-device  
# - rhythm-game-submit-run
```

### 3. Verify Fly.io Service

```bash
# Check service is running
curl https://tunetown-attestation.fly.dev/

# Should return: "TuneTown Attestation Server is running!"
```

### 4. Test Edge Function → Fly.io Connection

```bash
# Test from your local machine (replace with your Supabase URL)
curl -X POST https://[your-project].supabase.co/functions/v1/get-challenge \
  -H "Authorization: Bearer [anon-key]"

# Should return: {"challenge": "[uuid]"}
```

---

## 📱 iOS Client Configuration

### No Additional Configuration Needed! ✅

The iOS client is already configured to:
- Use your Supabase project URL (from `SupabaseManager`)
- Call the correct Edge Function endpoints
- Send attestation headers automatically

**Just make sure:**
- Your app's Bundle ID matches: `com.liglius.tunetown`
- Your app is signed with Team ID: `5X83WQBKD2`
- App Attestation capability is enabled in Xcode

---

## 🚀 Deployment Order

1. **First:** Apply database migration
2. **Second:** Deploy Edge Functions
3. **Third:** Set environment variables (Supabase + Fly.io)
4. **Fourth:** Verify everything works
5. **Fifth:** Test on a real iOS device

---

## ⚠️ Important Notes

### Bundle ID & Team ID
- These must match exactly what's in your app's certificate
- If you get "appId does not match" errors, check:
  - Bundle ID in Xcode project settings
  - Team ID in Apple Developer portal
  - Fly.io secrets match your app's certificate

### Simulator Support
- App Attestation doesn't work on iOS Simulator
- The code automatically returns "SIMULATOR" values
- Backend skips verification for simulator requests
- **Always test on a real device!**

### Environment Variables
- Supabase Edge Functions automatically have access to:
  - `SUPABASE_URL`
  - `SUPABASE_SERVICE_ROLE_KEY`
  - `SUPABASE_ANON_KEY`
- You only need to set `ATTESTATION_SERVER_URL` manually

---

## ✅ Quick Deployment Commands

```bash
# 1. Apply database migration
cd tune64
supabase db push

# 2. Deploy all Edge Functions
supabase functions deploy get-challenge
supabase functions deploy register-device
supabase functions deploy rhythm-game-submit-run

# 3. Set Supabase secret
supabase secrets set ATTESTATION_SERVER_URL=https://tunetown-attestation.fly.dev

# 4. Set Fly.io secrets
cd ../attestation-server
fly secrets set BUNDLE_IDENTIFIER="com.liglius.tunetown" --app tunetown-attestation
fly secrets set TEAM_IDENTIFIER="5X83WQBKD2" --app tunetown-attestation

# 5. Verify Fly.io service
curl https://tunetown-attestation.fly.dev/
```

---

## 🎯 Summary

**You need to deploy:**
1. ✅ Database migration (1 SQL file)
2. ✅ 3 Supabase Edge Functions
3. ✅ 1 environment variable in Supabase
4. ✅ 2 environment variables in Fly.io

**Total deployment time:** ~10-15 minutes

**After deployment:** Test on a real iOS device to verify the full flow works!

