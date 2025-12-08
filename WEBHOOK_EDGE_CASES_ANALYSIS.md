# Superwall Webhook Edge Cases Analysis

## ✅ Handled Edge Cases

### 1. Missing/Null Values ✅
- **productId**: Checked (line 118-121) → Returns 400
- **originalAppUserId**: Checked (line 130-133) → Returns 400
- **expirationAtMs**: Handled (line 161-164) → Sets to null if missing
- **event.data**: Handled (line 100) → Defaults to `{}`
- **event.name**: Handled (line 101) → Falls back to `rootType`

### 2. Invalid Data Formats ✅
- **UUID format**: Validated (line 139-143) → Returns 400 if invalid
- **expirationAtMs**: Handled (line 161-164) → Converts to ISO string or null
- **Invalid JSON**: Handled by try-catch (line 72-222)

### 3. Event Type Handling ✅
- **Unknown event types**: Handled (line 155-159) → Returns 200 (no-op)
- **Unknown products**: Handled (line 123-128) → Returns 200 (ignored)
- **Missing event name**: Handled (line 101) → Falls back to rootType

### 4. Database Errors ✅
- **User doesn't exist**: Checked before upsert (line 177-186) → Returns 200
- **Foreign key violation**: Handled (line 206-209) → Returns 200
- **Other DB errors**: Handled (line 203-211) → Returns 500

### 5. User Existence ✅
- **User check**: Done before upsert (line 179-186)
- **Prevents retries**: Returns 200 (not 400/500) to prevent Superwall retries

### 6. Expiration Handling ✅
- **Lifetime products**: Sets `expires_at = null` (line 161-164)
- **Missing expiration**: Sets `expires_at = null`
- **Invalid expiration**: Handled by Date conversion

### 7. Product Changes ✅
- **product_change event**: In ACTIVE_EVENTS (line 42)
- **Updates product_id**: Upsert updates product_id when product changes

### 8. Security ✅
- **Svix signature**: Verified (line 89-96)
- **UUID validation**: Validated (line 139-143)
- **User existence**: Checked before database operations

---

## ⚠️ Potential Edge Cases to Consider

### 1. Idempotency (Duplicate Events) ⚠️

**Issue**: Webhooks can be delivered multiple times. Currently, the function uses `upsert` which is somewhat idempotent, but doesn't prevent processing the same event multiple times.

**Current Behavior**:
- Uses `upsert` with `onConflict: "user_id,entitlement"`
- Same event processed multiple times will update the same row
- Not harmful, but inefficient

**Recommendation**: Add event ID tracking for true idempotency:
```typescript
const eventId = data.id as string | undefined;
// Store processed event IDs and skip duplicates
```

**Priority**: Medium (current approach works, but could be optimized)

---

### 2. Race Conditions ⚠️

**Issue**: If two webhooks arrive simultaneously for the same user/entitlement, there could be race conditions.

**Current Behavior**:
- Uses `upsert` which handles concurrent updates
- Database constraints prevent duplicates
- Should be safe, but not explicitly tested

**Recommendation**: Monitor for any race condition issues in production.

**Priority**: Low (upsert should handle this)

---

### 3. Invalid Expiration Dates ⚠️

**Issue**: What if `expirationAtMs` is a negative number or invalid timestamp?

**Current Behavior**:
- `new Date(expirationAtMs)` will create an invalid date
- `.toISOString()` on invalid date returns `"Invalid Date"` string
- This would be stored in database as invalid timestamp

**Recommendation**: Add validation:
```typescript
const expiresAt = isLifetime || !expirationAtMs
  ? null
  : (() => {
      const date = new Date(expirationAtMs);
      return isNaN(date.getTime()) ? null : date.toISOString();
    })();
```

**Priority**: Medium (should validate dates)

---

### 4. Status Transitions ⚠️

**Issue**: What if an "expiration" event arrives but the entitlement is already "cancelled"?

**Current Behavior**:
- Upsert will overwrite status
- Last event wins
- This might be correct, but could cause confusion

**Recommendation**: Consider logging status transitions for debugging.

**Priority**: Low (current behavior is probably fine)

---

### 5. Lifetime Product Expiration Events ⚠️

**Issue**: What if Superwall sends an "expiration" event for a lifetime product?

**Current Behavior**:
- Would set `status = "expired"` even though it's lifetime
- `expires_at` would remain `null`
- View would filter it out (status ≠ 'active')

**Recommendation**: Add check to prevent expiring lifetime products:
```typescript
if (name === "expiration" && isLifetime) {
  console.log("⚠️ Ignoring expiration event for lifetime product");
  return new Response("Lifetime products don't expire", { status: 200 });
}
```

**Priority**: Low (unlikely to happen, but should be handled)

---

### 6. Missing Svix Headers ⚠️

**Issue**: What if Svix headers are missing or malformed?

**Current Behavior**:
- Uses `?? ""` to default empty strings (line 84-86)
- Svix verification will fail if headers are invalid
- Returns 400 on verification failure

**Recommendation**: Current behavior is correct.

**Priority**: Low (already handled)

---

### 7. Empty Body ⚠️

**Issue**: What if request body is empty?

**Current Behavior**:
- `await req.text()` on empty body returns empty string
- JSON.parse("") throws error
- Caught by try-catch, returns 400

**Recommendation**: Current behavior is correct.

**Priority**: Low (already handled)

---

### 8. Concurrent Upserts for Same User ⚠️

**Issue**: What if two webhooks arrive for the same user/entitlement simultaneously?

**Current Behavior**:
- Database `upsert` with `onConflict` handles this
- Last write wins (based on `updated_at`)
- Should be safe

**Recommendation**: Current behavior should be fine, but monitor for issues.

**Priority**: Low (database handles this)

---

## 🔧 Recommended Improvements

### High Priority
1. **Add expiration date validation** (invalid dates)
2. **Add idempotency tracking** (prevent duplicate processing)

### Medium Priority
3. **Add lifetime product expiration check** (prevent expiring lifetime)
4. **Add status transition logging** (for debugging)

### Low Priority
5. **Monitor for race conditions** (should be fine with upsert)
6. **Add more detailed error logging** (already pretty good)

---

## ✅ Summary

**Most edge cases are handled well!** The function:
- ✅ Validates all required fields
- ✅ Handles missing/null values
- ✅ Checks user existence
- ✅ Handles database errors
- ✅ Validates UUID format
- ✅ Handles lifetime products
- ✅ Handles unknown events/products gracefully

**Minor improvements** could be made for:
- ⚠️ Idempotency (duplicate event prevention)
- ⚠️ Expiration date validation (invalid timestamps)
- ⚠️ Lifetime product expiration protection

Overall, the implementation is **robust and handles most edge cases correctly**.
