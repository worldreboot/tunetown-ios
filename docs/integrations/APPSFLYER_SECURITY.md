# AppsFlyer Referral Security - Anti-Spoofing Protection

## 🔒 Security Measures Implemented

### 1. **No Direct Database Access**
❌ **REMOVED**: Users can no longer directly insert into `referrals` table  
✅ **SECURE**: All referral creation goes through server-side edge function

**Before (Insecure):**
```swift
// ❌ Users could spoof any referrer_user_id
client.from("referrals").insert(...)
```

**After (Secure):**
```swift
// ✅ Validated server-side
client.functions.invoke("claim-appsflyer-referral", ...)
```

### 2. **Server-Side Validation**
The `claim-appsflyer-referral` edge function validates:

✅ **Authentication Required** - User must be authenticated  
✅ **UUID Format Validation** - Referrer ID must be valid UUID format  
✅ **Referrer Existence Check** - Referrer must exist in profiles table  
✅ **Self-Referral Prevention** - Users cannot refer themselves  
✅ **Duplicate Prevention** - Unique constraint on `referred_user_id`  
✅ **Time Window Validation** - Optional 30-day expiration from install  
✅ **Race Condition Protection** - Handles concurrent requests safely  

### 3. **Database-Level Security**

**RLS Policies:**
- ✅ Only `service_role` can INSERT into `referrals` table
- ✅ Users can only SELECT their own referrals
- ✅ No direct user INSERT permissions

**Constraints:**
- ✅ Unique constraint on `referred_user_id` (one referral per user)
- ✅ Foreign key to `profiles` (referrer must exist)
- ✅ Self-referral check in pending_referrals table

### 4. **Validation Flow**

```
1. AppsFlyer Attribution
   └─> Referrer ID stored in UserDefaults (client-side only)

2. User Signs Up/Logs In
   └─> App calls secure edge function with referrer ID

3. Edge Function Validates
   ├─> ✅ User is authenticated
   ├─> ✅ Referrer ID is valid UUID
   ├─> ✅ Referrer exists in database
   ├─> ✅ Not a self-referral
   ├─> ✅ User not already referred
   └─> ✅ Within time window (if timestamp provided)

4. Secure Creation
   └─> Service role creates referral in database
```

## 🛡️ Attack Prevention

### **Attack: User Spoofs Referrer ID**
**Prevention:**
- ✅ Server validates referrer exists in `profiles` table
- ✅ Foreign key constraint ensures referrer is valid
- ✅ No client-side database access

### **Attack: User Creates Multiple Referrals**
**Prevention:**
- ✅ Unique constraint on `referred_user_id`
- ✅ Server checks for existing referral before insert
- ✅ Handles race conditions

### **Attack: Self-Referral**
**Prevention:**
- ✅ Client-side check (early rejection)
- ✅ Server-side validation (`referrer_user_id != referred_user_id`)
- ✅ Database constraint in `pending_referrals` table

### **Attack: Stale Referral Claims**
**Prevention:**
- ✅ Optional time window validation (30 days)
- ✅ Timestamp validation (no future dates)
- ✅ Install timestamp from AppsFlyer attribution

### **Attack: Direct Database Manipulation**
**Prevention:**
- ✅ RLS policy blocks user INSERT
- ✅ Only `service_role` can create referrals
- ✅ Edge function enforces all validation

## 📊 Security Validation Checks

### Edge Function Validates:

1. **Authentication**
   ```typescript
   const { user } = await supabaseClient.auth.getUser();
   // Returns 401 if not authenticated
   ```

2. **Referrer ID Format**
   ```typescript
   if (!uuidRegex.test(referrer_user_id)) {
     return 400; // Invalid format
   }
   ```

3. **Referrer Exists**
   ```typescript
   const referrerProfile = await supabaseAdmin
     .from('profiles')
     .select('id')
     .eq('id', referrer_user_id)
     .single();
   // Returns 404 if referrer doesn't exist
   ```

4. **Self-Referral Check**
   ```typescript
   if (referrer_user_id === referredUserId) {
     return 400; // Cannot refer yourself
   }
   ```

5. **Duplicate Check**
   ```typescript
   const existingReferral = await supabaseAdmin
     .from('referrals')
     .select('id')
     .eq('referred_user_id', referredUserId)
     .single();
   // Returns existing referral if found
   ```

6. **Time Window (if provided)**
   ```typescript
   if (daysSinceInstall > 30) {
     return 400; // Expired
   }
   ```

## 🔐 Database Security

### RLS Policies:
```sql
-- Only service role can insert
CREATE POLICY "Only service role can insert referrals"
ON referrals FOR INSERT
TO service_role
WITH CHECK (true);

-- Users can view their own referrals
CREATE POLICY "Users can view own referrals"
ON referrals FOR SELECT
TO authenticated
USING (
  auth.uid() = referrer_user_id OR 
  auth.uid() = referred_user_id
);
```

### Constraints:
- ✅ `referred_user_id` UNIQUE - One referral per user
- ✅ Foreign key to `profiles` - Referrer must exist
- ✅ NOT NULL constraints - Required fields enforced

## 🧪 Testing Security

### Try to Spoof Referral (Should Fail):
```swift
// ❌ This will fail - no direct INSERT permission
try await client.from("referrals").insert([
    "referrer_user_id": "fake-uuid",
    "referred_user_id": currentUserId
])
```

### Valid Referral (Should Succeed):
```swift
// ✅ This will succeed - validated server-side
try await client.functions.invoke("claim-appsflyer-referral", body: [
    "referrer_user_id": validReferrerId,  // Must exist in profiles
    "appsflyer_uid": appsflyerUid,        // Optional validation
    "install_timestamp": installTime       // Optional time validation
])
```

## 📝 Edge Function Details

**Location:** `tune64/supabase/functions/claim-appsflyer-referral/index.ts`

**Request Format:**
```json
{
  "referrer_user_id": "uuid",
  "appsflyer_uid": "optional-string",
  "install_timestamp": "ISO8601-timestamp"
}
```

**Response Format:**
```json
{
  "success": true,
  "referral": {
    "id": 123,
    "referrer_user_id": "uuid",
    "referred_user_id": "uuid",
    "attributed_at": "ISO8601-timestamp"
  }
}
```

**Error Responses:**
- `401` - Unauthorized (not authenticated)
- `400` - Bad request (invalid data, self-referral, expired, etc.)
- `404` - Referrer not found
- `500` - Server error

## ✅ Security Checklist

- ✅ Users cannot directly insert referrals
- ✅ All referrals validated server-side
- ✅ Referrer existence verified
- ✅ Self-referrals prevented
- ✅ Duplicate referrals prevented
- ✅ Time window validation (optional)
- ✅ Authentication required
- ✅ UUID format validation
- ✅ Race condition protection
- ✅ RLS policies enforced
- ✅ Foreign key constraints
- ✅ Unique constraints

## 🚀 Deployment

1. **Deploy Edge Function:**
   ```bash
   cd tune64/supabase/functions/claim-appsflyer-referral
   supabase functions deploy claim-appsflyer-referral
   ```

2. **Verify Migration:**
   - Check that INSERT policy was removed
   - Verify service role policy exists
   - Confirm RLS is enabled

3. **Test:**
   - Try to create referral via edge function
   - Verify validation works
   - Confirm spoofing attempts fail

## 🔍 Monitoring

Monitor edge function logs for:
- Failed validation attempts (potential attacks)
- Unusual referral patterns
- Rate limiting (if implemented)

The referral system is now **secure against spoofing attacks**! 🎉

