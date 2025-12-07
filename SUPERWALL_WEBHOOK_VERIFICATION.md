# Superwall Webhook Edge Function API Verification

## ✅ Verification Summary

**Status**: All API calls are **CORRECT** ✅

The webhook edge function correctly uses Supabase APIs and matches the database schema.

---

## 1. Supabase Client Initialization ✅

**Code (lines 150-159)**:
```typescript
const supabaseUrl = Deno.env.get("SUPABASE_URL");
const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

if (!supabaseUrl || !supabaseServiceKey) {
  console.error("Missing Supabase configuration");
  return new Response("Server misconfigured", { status: 500 });
}

const supabase = createClient(supabaseUrl, supabaseServiceKey);
```

**Verification**:
- ✅ Uses service role key (bypasses RLS automatically)
- ✅ Pattern matches other edge functions in codebase
- ✅ Environment variables properly checked
- ✅ Consistent with `tune64/supabase/functions/*/index.ts` patterns

---

## 2. Table Name ✅

**Code (line 162)**:
```typescript
await supabase.from("user_entitlements").upsert(...)
```

**Schema (migration file)**:
```sql
create table if not exists public.user_entitlements (...)
```

**Verification**:
- ✅ Table name matches: `user_entitlements`
- ✅ Schema is in `public` schema (default, so explicit schema prefix not needed)

---

## 3. Column Names & Types ✅

### Verification Matrix

| Code Column | Schema Column | Code Value Type | Schema Type | Match |
|------------|---------------|-----------------|-------------|-------|
| `user_id` | `user_id` | `string` (UUID) | `uuid` | ✅ |
| `entitlement` | `entitlement` | `"pro" \| "boost"` | `text` (check constraint) | ✅ |
| `status` | `status` | `"active" \| "expired" \| "cancelled"` | `text` (check constraint) | ✅ |
| `product_id` | `product_id` | `string` | `text` | ✅ |
| `expires_at` | `expires_at` | `string \| null` (ISO8601) | `timestamptz \| null` | ✅ |
| `updated_at` | `updated_at` | `string` (ISO8601) | `timestamptz` | ✅ |

### Detailed Column Verification

**user_id** (line 164):
```typescript
user_id: userId,  // UUID string from webhook
```
- ✅ Type: String (UUID format validated on line 124-128)
- ✅ Schema: `uuid not null references auth.users(id) on delete cascade`
- ✅ Format validated before database call

**entitlement** (line 165):
```typescript
entitlement,  // "pro" | "boost" from PRODUCT_MAP
```
- ✅ Values: `"pro"` or `"boost"` (from PRODUCT_MAP, line 130)
- ✅ Schema: `text not null check (entitlement in ('pro', 'boost'))`
- ✅ Values match check constraint exactly

**status** (line 166):
```typescript
status,  // "active" | "expired" | "cancelled"
```
- ✅ Values: `"active"`, `"expired"`, or `"cancelled"` (lines 133-138)
- ✅ Schema: `text not null check (status in ('active', 'expired', 'cancelled'))`
- ✅ Logic correctly maps events to status:
  - ACTIVE_EVENTS → `"active"`
  - `expiration` event → `"expired"`
  - Other INACTIVE_EVENTS → `"cancelled"`

**product_id** (line 167):
```typescript
product_id: productId,  // Product ID string from webhook
```
- ✅ Type: String
- ✅ Schema: `text not null`
- ✅ Validated exists and in PRODUCT_MAP (lines 103-113)

**expires_at** (line 168):
```typescript
expires_at: expiresAt,  // ISO8601 string or null
```
- ✅ Type: `string | null`
- ✅ Schema: `timestamptz` (nullable)
- ✅ Conversion logic (lines 145-148):
  - Lifetime products: `null` ✅
  - Missing expirationAtMs: `null` ✅
  - Subscriptions: ISO8601 string via `new Date(expirationAtMs).toISOString()` ✅
- ✅ PostgreSQL accepts ISO8601 format for `timestamptz`

**updated_at** (line 169):
```typescript
updated_at: new Date().toISOString()
```
- ✅ Type: ISO8601 string
- ✅ Schema: `timestamptz default now()` (but explicitly set, which is fine)
- ✅ Manually updated on each upsert (correct)

---

## 4. Primary Key & Upsert Conflict Resolution ✅

**Code (lines 162-174)**:
```typescript
await supabase.from("user_entitlements").upsert(
  { ... },
  {
    onConflict: "user_id,entitlement",
  }
);
```

**Schema**:
```sql
primary key (user_id, entitlement)
```

**Verification**:
- ✅ Composite primary key matches: `(user_id, entitlement)`
- ✅ `onConflict` syntax correct: `"user_id,entitlement"` (comma-separated string)
- ✅ Pattern matches other functions:
  - `populate-weighted-lootbox/index.ts`: `onConflict: 'pool_id,track_id'` ✅
  - `unbox-artist-crate/index.ts`: `onConflict: 'artist_spotify_id,artist_name'` ✅

**Behavior**:
- If row exists with same `user_id` + `entitlement` → **UPDATE**
- If row doesn't exist → **INSERT**
- This correctly handles:
  - User purchases same entitlement type again (updates status/product_id/expires_at)
  - User purchases different entitlement type (creates new row)

---

## 5. RLS (Row Level Security) ✅

**Schema RLS Policy**:
```sql
-- RLS Policy: Only service role can insert/update (via edge function)
create policy "Service role can manage entitlements"
  on public.user_entitlements
  for all
  using (false)  -- No direct client access
  with check (false);
```

**Code**:
```typescript
const supabase = createClient(supabaseUrl, supabaseServiceKey);
// Uses SUPABASE_SERVICE_ROLE_KEY
```

**Verification**:
- ✅ **Service role key bypasses RLS automatically** in Supabase
- ✅ The RLS policy prevents direct client access (good security)
- ✅ Edge function with service role key can insert/update (expected behavior)
- ✅ This is the correct pattern for webhook operations

---

## 6. Event Type Mapping ✅

### Active Events (line 36-42)
```typescript
const ACTIVE_EVENTS = [
  "initial_purchase",
  "renewal",
  "uncancellation",
  "subscription_extended",
  "non_renewing_purchase",
];
```
- ✅ All map to `status: "active"` (line 135)
- ✅ Correct for subscription activation scenarios

### Inactive Events (line 44-49)
```typescript
const INACTIVE_EVENTS = [
  "expiration",
  "cancellation",
  "billing_issue",
  "subscription_paused",
];
```
- ✅ `expiration` → `status: "expired"` (line 137)
- ✅ Others → `status: "cancelled"` (line 137)
- ✅ Correct distinction between expired and cancelled

---

## 7. Product ID Mapping ✅

**PRODUCT_MAP (lines 7-34)**:
```typescript
"com.liglius.tunetown.lifetime": { entitlement: "pro", kind: "lifetime" },
"com.liglius.tunetown.pro.monthly": { entitlement: "pro", kind: "subscription" },
"com.liglius.tunetown.pro.yearly": { entitlement: "pro", kind: "subscription" },
"com.liglius.tunetown.boost.weekly": { entitlement: "boost", kind: "subscription" },
"com.liglius.tunetown.boost.monthly": { entitlement: "boost", kind: "subscription" },
```

**Verification**:
- ✅ All product IDs match App Store Connect format
- ✅ Entitlement values match database constraint: `('pro', 'boost')`
- ✅ Lifetime products correctly identified (affects `expires_at` logic)

---

## 8. UUID Validation ✅

**Code (lines 120-128)**:
```typescript
const userId = originalAppUserId.replace("$SuperwallAlias:", "");
const uuidRegex = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
if (!uuidRegex.test(userId)) {
  console.error("Invalid user ID format:", userId);
  return new Response("Invalid user ID format", { status: 400 });
}
```

**Verification**:
- ✅ Validates UUID format before database call
- ✅ Strips Superwall alias prefix if present
- ✅ Matches PostgreSQL UUID format requirements
- ✅ Prevents invalid data from reaching database

---

## 9. Error Handling ✅

**Code**:
```typescript
const { error } = await supabase.from("user_entitlements").upsert(...);

if (error) {
  console.error("Supabase error:", error);
  return new Response("DB error", { status: 500 });
}
```

**Verification**:
- ✅ Checks for errors after upsert
- ✅ Logs error details for debugging
- ✅ Returns appropriate HTTP status code (500)
- ✅ Prevents silent failures

---

## 10. Missing Fields Handling ✅

**Verification**:
- ✅ `productId` checked (lines 103-106)
- ✅ `originalAppUserId` checked (lines 115-118)
- ✅ Unknown products handled gracefully (lines 108-113) - returns 200 OK (no-op)
- ✅ Invalid UUID rejected (lines 124-128)

---

## 11. Date/Time Handling ✅

**Code (lines 145-148)**:
```typescript
const expiresAt =
  isLifetime || !expirationAtMs
    ? null
    : new Date(expirationAtMs).toISOString();
```

**Verification**:
- ✅ Lifetime products: `null` (correct)
- ✅ Missing expiration: `null` (correct)
- ✅ Subscriptions: Converts milliseconds to ISO8601 string
- ✅ PostgreSQL `timestamptz` accepts ISO8601 format
- ✅ Timezone handled correctly (ISO8601 includes timezone info)

---

## 12. Database Trigger Sync ✅

**Schema**:
```sql
create trigger sync_subscription_tier_trigger
  after insert or update or delete on public.user_entitlements
  for each row
  execute function sync_profiles_subscription_tier();
```

**Verification**:
- ✅ Trigger fires automatically on upsert
- ✅ Updates `profiles.subscription_tier` based on active pro entitlement
- ✅ Updates `profiles.pro_tier_expires_at`
- ✅ No additional code needed in edge function

---

## Potential Issues Found

### ⚠️ None Found - All Checks Pass

All API calls are correctly implemented and match the database schema.

---

## Recommendations

### 1. Consider Adding Returned Data Logging (Optional)
```typescript
const { data, error } = await supabase.from("user_entitlements").upsert(...);
if (!error && data) {
  console.log(`Upserted row:`, data);
}
```

### 2. Consider Adding Idempotency Check (Future Enhancement)
Superwall webhooks may retry, so consider checking if update would change anything:
```typescript
// Could check current state before upsert to avoid unnecessary updates
// But current implementation is fine - upsert is idempotent
```

### 3. Monitor for Schema Changes
If you change the `user_entitlements` table schema, update this verification:
- Column names
- Check constraints
- Primary key
- RLS policies

---

## Conclusion

✅ **All API calls are correct and properly configured.**

The webhook edge function:
- Uses correct Supabase client initialization (service role)
- Matches all database column names and types
- Uses proper upsert syntax for composite primary key
- Handles all data type conversions correctly
- Has appropriate error handling
- Follows patterns consistent with other edge functions in the codebase

**No changes needed.** The function is ready for production use.
