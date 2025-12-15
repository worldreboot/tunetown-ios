# Delete User Function Fixes

## Issues Identified

Based on the error logs, three main issues were preventing user deletion:

### 1. Foreign Key Constraint Violation ❌
**Error**: `update or delete on table "user_drops" violates foreign key constraint "rhythm_game_runs_user_drop_id_fkey"`

**Root Cause**: 
- `rhythm_game_runs` table has a foreign key to `user_drops` with `ON DELETE RESTRICT`
- The code tried to delete `rhythm_game_runs` first, but if it failed, it would continue anyway
- Then when trying to delete `user_drops`, the foreign key constraint would fail because `rhythm_game_runs` still referenced it

**Fix**: 
- Made `rhythm_game_runs` deletion **fail hard** - if it fails, the entire deletion process stops
- This ensures we never try to delete `user_drops` while `rhythm_game_runs` still reference it

### 2. Missing Table Error ❌
**Error**: `relation "public.provider_tokens" does not exist` (error code 42P01)

**Root Cause**: 
- The code tried to delete from `provider_tokens` table, but the table doesn't exist in the database

**Fix**: 
- Removed `provider_tokens` from the deletion list
- Added error handling to gracefully skip tables that don't exist (42P01 error code)

### 3. Display Boards Deletion Order Bug ❌
**Issue**: The code deleted `display_boards` in the loop, then tried to query `display_boards` to get board IDs for deleting `display_board_items`

**Root Cause**: 
- Can't query a table after it's been deleted
- `display_board_items` references `display_boards`, so items must be deleted first

**Fix**: 
- Moved `display_board_items` deletion to **before** the main loop
- Get board IDs first, delete items, then delete boards in the loop

## Changes Made

### 1. Critical Deletion Order Enforcement
```typescript
// Before: Would continue even if rhythm_game_runs deletion failed
if (rhythmRunsError) {
  console.log('Error deleting rhythm_game_runs:', rhythmRunsError);
  // Continue - this might fail if there are no runs
}

// After: Fails hard if rhythm_game_runs can't be deleted
if (rhythmRunsError) {
  console.error('Error deleting rhythm_game_runs:', rhythmRunsError);
  return new Response(JSON.stringify({ 
    error: "Failed to delete rhythm game runs",
    details: rhythmRunsError.message || JSON.stringify(rhythmRunsError)
  }), {
    status: 500,
    headers: { 'Content-Type': 'application/json' }
  });
}
```

### 2. Removed Non-Existent Table
```typescript
// Before:
const tablesWithUserId = [
  // ...
  'provider_tokens',  // ❌ Table doesn't exist
  // ...
];

// After:
const tablesWithUserId = [
  // ...
  // 'provider_tokens', // REMOVED - table doesn't exist
  // ...
];
```

### 3. Better Foreign Key Error Handling
```typescript
if (error) {
  // Check if it's a foreign key constraint violation
  if (error.code === '23503') {
    console.error(`Foreign key constraint violation when deleting from ${table}:`, error);
    return new Response(JSON.stringify({ 
      error: `Failed to delete from ${table} due to foreign key constraint`,
      details: error.message || JSON.stringify(error)
    }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' }
    });
  }
  
  // Handle missing tables gracefully
  if (error.code === '42P01') {
    console.log(`Table ${table} does not exist - skipping`);
    continue;
  }
}
```

### 4. Fixed Display Boards Deletion Order
```typescript
// Before: Deleted display_boards in loop, then tried to query it
for (const table of tablesWithUserId) {
  // ... deletes display_boards ...
}
// Then tries to query display_boards (already deleted!)

// After: Delete display_board_items FIRST, then delete display_boards
// Get board IDs first
const { data: userBoards } = await supabaseClient
  .from('display_boards')
  .select('id')
  .eq('user_id', user_id);

// Delete items
if (userBoards && userBoards.length > 0) {
  // ... delete display_board_items ...
}

// Then delete display_boards in the loop
```

## Deletion Order (Corrected)

1. ✅ Delete `rhythm_game_runs` (CRITICAL - must succeed)
2. ✅ Delete `display_board_items` (before display_boards)
3. ✅ Delete `user_drops` (now safe since rhythm_game_runs are gone)
4. ✅ Delete other tables with `user_id` column
5. ✅ Delete auth user (cascades to profile)

## Testing Recommendations

1. **Test with user who has rhythm game runs**:
   - Create a user
   - Play rhythm game to create runs
   - Try to delete account
   - Should succeed now

2. **Test with user who has display boards**:
   - Create a user
   - Create display boards with items
   - Try to delete account
   - Should succeed now

3. **Test error handling**:
   - If `rhythm_game_runs` deletion fails, should return clear error
   - Should not attempt to delete `user_drops` if runs still exist

## Deployment

After deploying this fix:
1. The delete user function should work correctly
2. Foreign key constraint violations should be caught and reported clearly
3. Missing tables will be skipped gracefully
4. Deletion order is now correct for all dependencies
