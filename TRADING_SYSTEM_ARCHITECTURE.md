# Trading System Architecture & Logic Documentation

## Overview
This document provides a comprehensive end-to-end analysis of the trading system architecture, including database schema, RPC functions, triggers, client flows, and security considerations. This is intended for architectural review and bug analysis.

---

## 1. Database Schema

### Core Tables

#### `trade_offers`
Primary table storing trade offer records.

**Columns:**
- `id` (uuid, PK)
- `proposer_user_id` (uuid, FK → profiles.id)
- `receiver_user_id` (uuid, FK → profiles.id)
- `status` (text): `'pending'`, `'accepted'`, `'declined'`, `'cancelled_by_proposer'`, `'invalid'`
- `proposer_currency_offered` (numeric, ≥ 0)
- `receiver_currency_requested` (numeric, ≥ 0)
- `source_listing_id` (uuid, nullable, FK → trade_listings.id)
- `created_at` (timestamp)
- `updated_at` (timestamp)

**Constraints:**
- `proposer_user_id <> receiver_user_id` (CHECK constraint)
- Currency amounts must be ≥ 0

#### `trade_listings`
Public listings where users advertise items they want to trade.

**Columns:**
- `id` (uuid, PK)
- `lister_user_id` (uuid, FK → profiles.id)
- `wants_description` (text, nullable)
- `is_active` (boolean)
- `created_at` (timestamp)

#### `trade_offer_drop_items`
Junction table linking trade offers to user drops.

**Columns:**
- `id` (bigint, PK)
- `trade_offer_id` (uuid, FK → trade_offers.id)
- `user_drop_id` (bigint, FK → user_drops.id)
- `item_role` (enum): `'proposer'` or `'receiver'`

#### `trade_offer_inventory_items`
Junction table linking trade offers to inventory items.

**Columns:**
- `id` (bigint, PK)
- `trade_offer_id` (uuid, FK → trade_offers.id)
- `user_inventory_id` (bigint, FK → user_inventory.id)
- `item_role` (enum): `'proposer'` or `'receiver'`

#### `trade_listing_items`
Junction table linking listings to items (drops or inventory).

**Columns:**
- `id` (bigint, PK)
- `listing_id` (uuid, FK → trade_listings.id)
- `user_drop_id` (bigint, nullable, FK → user_drops.id)
- `user_inventory_id` (bigint, nullable, FK → user_inventory.id)

#### `trade_interactions`
Audit log of actions on trade offers (messages, accepts, declines, cancels).

**Columns:**
- `id` (bigint, PK)
- `trade_offer_id` (uuid, FK → trade_offers.id)
- `actor_user_id` (uuid, FK → profiles.id)
- `action_type` (text): `'message'`, `'accept'`, `'decline'`, `'cancel_offer'`
- `message_text` (text, nullable, max 200 chars)
- `created_at` (timestamp)

### Item Status Enum (`trade_status_enum`)
- `'available'`: Item is available for trading
- `'listed'`: Item is in a public trade listing
- `'in_offer'`: Item is committed in a pending trade offer

**Status Flow:**
```
available → listed (when creating listing)
available → in_offer (when creating offer)
listed → in_offer (when creating offer from listing)
in_offer → available (when offer cancelled/declined, IF no other pending offers)
in_offer → available (when offer accepted, item transferred to new owner)
```

---

## 2. RPC Functions

### 2.1 `create_trade_listing`
Creates a public trade listing.

**Parameters:**
- `drop_ids_to_list` (bigint[])
- `inventory_ids_to_list` (bigint[])
- `wants_description_in` (text, nullable)

**Validation:**
1. Pro status check (subscription_tier = 'pro' OR user_current_access.is_pro = true)
2. At least one item required
3. All items must be owned by caller
4. All items must have status `'available'`

**Actions:**
1. Creates `trade_listings` record
2. Updates all items to `trade_status = 'listed'`
3. Links items via `trade_listing_items`

**Returns:** `uuid` (listing_id)

---

### 2.2 `create_trade_offer`
Creates a trade offer between two users.

**Parameters:**
- `receiver_user_id_in` (uuid)
- `proposer_drop_ids_in` (bigint[], nullable)
- `proposer_inventory_ids_in` (bigint[], nullable)
- `receiver_drop_ids_in` (bigint[], nullable)
- `receiver_inventory_ids_in` (bigint[], nullable)
- `proposer_currency_offered_in` (numeric, default 0)
- `receiver_currency_requested_in` (numeric, default 0)
- `source_listing_id_in` (uuid, nullable)
- `message_in` (text, nullable)

**Validation:**
1. Pro status check for proposer
2. Block check (no mutual blocks)
3. Cannot trade with self
4. Currency amounts ≥ 0
5. Must offer at least one item or currency
6. Must request at least one item or currency
7. Proposer currency balance check
8. **Proposer items**: Must be `'available'`, `'listed'`, or `'in_offer'` (allows reuse)
9. **Receiver items**: Must be `'available'` or `'listed'` (not `'in_offer'`)

**Actions:**
1. Creates `trade_offers` record with status `'pending'`
2. **Proposer items**: Sets status to `'in_offer'` ONLY if currently `'available'` or `'listed'` (preserves `'in_offer'` if already in another offer)
3. Links proposer items via `trade_offer_drop_items` / `trade_offer_inventory_items` with role `'proposer'`
4. **Receiver items**: Links ONLY (does NOT change status)
5. Links receiver items with role `'receiver'`
6. **Message handling**: Only accepts messages from `service_role` callers (silently discards from authenticated users)

**Returns:** `uuid` (offer_id)

**Security Note:** Messages from non-service_role callers are silently discarded. iOS clients should perform client-side inserts into `trade_interactions` if message persistence is required.

---

### 2.3 `accept_trade_offer`
Accepts a pending trade offer and executes the trade.

**Parameters:**
- `offer_id_in` (uuid)

**Validation:**
1. Receiver must be authenticated user
2. Offer must exist and be `'pending'`
3. Pro status check for receiver
4. **Pre-acceptance integrity checks** (with FOR UPDATE locks):
   - Proposer items: Must be owned by proposer AND status = `'in_offer'`
   - Receiver items: Must be owned by receiver AND status = `'available'` or `'listed'` (drops) / `'available'` (inventory)
   - Currency balance checks for both parties

**Actions (Atomic Transaction):**
1. Updates offer status to `'accepted'`
2. **Transfers proposer items** to receiver:
   - Updates `user_id` to receiver
   - Sets `trade_status = 'available'`
   - Removes from `trade_listing_items` if present
3. **Transfers receiver items** to proposer:
   - Updates `user_id` to proposer
   - Sets `trade_status = 'available'`
   - Removes from `trade_listing_items` if present
4. **Transfers currency**:
   - Deducts from proposer, adds to receiver (if proposer_currency_offered > 0)
   - Deducts from receiver, adds to proposer (if receiver_currency_requested > 0)
5. Logs `'accept'` interaction
6. Updates artist progress for both users (for all artists involved in traded items)

**Returns:** `boolean` (true on success)

**Error Handling:**
- All operations in a transaction; rolls back on any error
- Throws `ACCEPT_FAILED` exception on failure

**Security Note:** Currency updates are handled by `SECURITY DEFINER` function, but triggers on `profiles` table allow currency-only updates when no other sensitive fields change.

---

### 2.4 `decline_trade_offer`
Declines a pending trade offer (receiver action).

**Parameters:**
- `offer_id_in` (uuid)

**Validation:**
1. Receiver must be authenticated user
2. Offer must exist and be `'pending'`

**Actions:**
1. Updates offer status to `'declined'`
2. **Resets proposer items** (only if not in other pending offers):
   - Checks if each item is in any other pending offers
   - Sets `trade_status = 'available'` ONLY if count = 0
3. Logs `'decline'` interaction

**Returns:** `boolean`

---

### 2.5 `cancel_trade_offer`
Cancels a pending trade offer (proposer action).

**Parameters:**
- `offer_id_in` (uuid)

**Validation:**
1. Proposer must be authenticated user
2. Offer must exist and be `'pending'`

**Actions:**
1. Updates offer status to `'cancelled_by_proposer'`
2. **Resets proposer items** (only if not in other pending offers):
   - Checks if each item is in any other pending offers
   - Sets `trade_status = 'available'` ONLY if count = 0
3. Logs `'cancel_offer'` interaction

**Returns:** `boolean`

---

### 2.6 `mark_invalid_trade_offers_stale`
Utility function to mark invalid offers as stale (for cleanup/maintenance).

**Logic:**
- Loops through all `'pending'` offers
- Validates that proposer items are still owned by proposer and have status `'in_offer'`
- Validates that receiver items are still owned by receiver and have correct status
- Marks offers as `'invalid'` if any items are invalid

**Returns:** `integer` (count of offers marked invalid)

**Note:** This function is primarily for maintenance. Automatic triggers handle most cases.

---

## 3. Database Triggers

### 3.1 `check_and_mark_invalid_offers()`
Trigger function that automatically marks offers as invalid when items become unavailable.

**Triggers:**
- `mark_invalid_offers_on_drop_trade`: Fires on `user_drops` UPDATE (user_id, trade_status) or DELETE
- `mark_invalid_offers_on_inventory_trade`: Fires on `user_inventory` UPDATE (user_id, trade_status) or DELETE

**Logic:**
1. **On DELETE**: Finds all pending offers containing the deleted item, marks them `'invalid'`
2. **On UPDATE (user_id change)**: Finds all pending offers containing the traded item, marks them `'invalid'`
3. **On UPDATE (trade_status change)**:
   - Proposer items: If status changes from `'in_offer'` to something else, marks offer `'invalid'`
   - Receiver items: If status changes from `'available'`/`'listed'` to something else, marks offer `'invalid'`

**Note:** This ensures offers are automatically invalidated when items are traded away, deleted, or status changes inappropriately.

---

### 3.2 `prevent_sensitive_profile_updates()` / `check_safe_profile_update()`
Trigger functions that protect sensitive profile fields (including `in_game_currency`).

**Behavior:**
- Blocks updates to sensitive fields by non-service_role users
- **Exception**: Allows currency-only updates (when no other sensitive fields change)
- This exception enables `accept_trade_offer` to transfer currency via `SECURITY DEFINER` function

**Triggers:**
- `prevent_sensitive_profile_updates_trigger`: BEFORE UPDATE on `profiles`
- `enforce_safe_profile_update`: BEFORE UPDATE on `profiles` (additional check)

---

## 4. Client-Side Flows

### 4.1 Creating a Trade Listing (iOS)

1. User opens trade creation modal
2. Fetches user's available items (drops + inventory) with `trade_status IN ('available')`
3. User selects items to list
4. User optionally adds wants description
5. Calls `create_trade_listing` RPC
6. Items are set to `'listed'` status
7. Listing appears in trade feed

**Files:**
- `TuneTown/Views/TradeView.swift` (fetchInventory, handlePublish)
- `TuneTown/Views/CreateTradeModal.swift`

---

### 4.2 Making a Trade Offer (iOS)

1. User views a trade listing
2. Clicks "Make Offer" button
3. **Pro check**: If not Pro, shows paywall
4. Opens offer modal
5. Fetches user's available items with `trade_status IN ('available', 'listed', 'in_offer')` (allows reuse)
6. User selects items to offer
7. User selects items from listing they want
8. User optionally adds currency
9. User optionally adds message (iOS: message is passed but backend discards it for non-service_role)
10. Calls `create_trade_offer` RPC
11. Proposer items set to `'in_offer'` (if not already)
12. Offer appears in both users' inboxes

**Files:**
- `TuneTown/Views/TradeView.swift` (handleMakeOfferPress, fetchInventory with forOffers=true)
- `TuneTown/Views/MakeOfferModal.swift`

**Known Issue:** iOS messages are discarded by backend. React Native performs client-side insert into `trade_interactions`.

---

### 4.3 Viewing Trade Offers (Inbox)

**Incoming Offers (User is Receiver):**
- Query: `trade_offers` WHERE `receiver_user_id = user.id` AND `status = 'pending'`
- Includes: proposer profile, proposer items (drops), receiver items (drops), interactions (messages)

**Outgoing Offers (User is Proposer):**
- Query: `trade_offers` WHERE `proposer_user_id = user.id` AND `status = 'pending'`
- Includes: receiver profile, proposer items, receiver items, interactions

**Filtering:**
- Invalid offers are automatically excluded (status = `'invalid'` or filtered by triggers)
- Client-side validation in `transformOffers` checks item ownership (defensive)

**Files:**
- `TuneTown/Views/InboxView.swift` (fetchTradeOffers, transformOffers)
- `tune64/app/(tabs)/inbox.tsx` (React Native)

---

### 4.4 Accepting a Trade Offer

1. User views offer in inbox
2. **Pro check**: If not Pro, shows paywall
3. User confirms acceptance
4. Calls `accept_trade_offer` RPC
5. **Backend performs**:
   - Integrity checks (items still valid, currency sufficient)
   - Atomic transfer of items and currency
   - Updates artist progress
6. Offer status → `'accepted'`
7. Items transferred to new owners
8. Offer removed from inbox (status no longer `'pending'`)

**Files:**
- `TuneTown/Views/InboxView.swift` (handleAcceptOffer)
- `TuneTown/Views/ConfirmTradeModal.swift`

**Error Handling:**
- `PRO_REQUIRED`: Shows paywall
- `INSUFFICIENT_FUNDS`: Shows error message
- `INTEGRITY_ERROR`: Shows "items no longer available"
- `ACCEPT_FAILED`: Generic error message

---

### 4.5 Declining/Cancelling a Trade Offer

**Decline (Receiver):**
1. User clicks decline
2. Confirmation dialog
3. Calls `decline_trade_offer` RPC
4. Offer status → `'declined'`
5. Proposer items reset to `'available'` (if not in other offers)
6. Offer removed from inbox

**Cancel (Proposer):**
1. User clicks cancel
2. Confirmation dialog
3. Calls `cancel_trade_offer` RPC
4. Offer status → `'cancelled_by_proposer'`
5. Proposer items reset to `'available'` (if not in other offers)
6. Offer removed from inbox

**Files:**
- `TuneTown/Views/InboxView.swift` (handleDeclineOffer, handleCancelOffer)

---

## 5. Security Considerations

### 5.1 Pro Status Checks
- All trading functions require Pro status
- Checks both `profiles.subscription_tier = 'pro'` AND `user_current_access.is_pro = true`
- Proposer checked on `create_trade_offer`
- Receiver checked on `accept_trade_offer`

### 5.2 Block Filtering
- `create_trade_offer` checks `user_blocks` table
- Blocks both directions (A blocks B OR B blocks A)
- Throws `ACTION_BLOCKED` exception

### 5.3 Message Security
- Messages in `create_trade_offer` are only accepted from `service_role`
- Authenticated users' messages are silently discarded
- React Native performs client-side insert into `trade_interactions` (with RLS)
- iOS does NOT perform client-side insert (messages lost)

### 5.4 Currency Updates
- Currency transfers handled by `SECURITY DEFINER` functions
- Triggers allow currency-only updates (no other sensitive fields)
- Prevents users from directly modifying currency

### 5.5 Item Ownership Validation
- All functions validate item ownership before operations
- Integrity checks on acceptance verify items still owned
- Triggers automatically invalidate offers when items traded away

### 5.6 RLS Policies
- `trade_interactions`: Users can insert if they're involved in the offer
- `trade_offers`: Users can view offers where they're proposer or receiver
- `profiles`: Users can only update safe fields (not currency, ratings, etc.)

---

## 6. Edge Cases & Known Issues

### 6.1 Multiple Offers with Same Items
**Status:** ✅ Fixed
- Proposer items can be in multiple pending offers
- Status remains `'in_offer'` when reused
- Only set back to `'available'` when last offer cancelled/declined

### 6.2 Invalid Offers
**Status:** ✅ Fixed
- Triggers automatically mark offers invalid when items traded/deleted
- Offers with status `'invalid'` are excluded from queries
- Utility function available for cleanup

### 6.3 Message Persistence (iOS)
**Status:** ⚠️ Known Issue
- iOS messages are discarded by backend RPC
- React Native performs client-side insert
- **Recommendation:** Add client-side insert to iOS codebase

### 6.4 Currency Transfer Errors
**Status:** ✅ Fixed
- Triggers allow currency-only updates
- Both `prevent_sensitive_profile_updates` and `check_safe_profile_update` updated

### 6.5 Race Conditions
**Potential Issues:**
- Two users accepting offers with same items simultaneously
- Solution: `FOR UPDATE` locks in `accept_trade_offer` integrity checks
- Transaction isolation prevents double-spending

### 6.6 Item Status Consistency
**Potential Issues:**
- Items in multiple offers could have inconsistent status
- Solution: Status only set to `'in_offer'` if currently `'available'` or `'listed'`
- Status only reset to `'available'` if not in other pending offers

---

## 7. Data Flow Diagrams

### 7.1 Creating an Offer
```
User selects items
  ↓
Client validates (UI)
  ↓
create_trade_offer RPC
  ↓
[Validation: Pro, blocks, ownership, status, currency]
  ↓
[Create trade_offers record]
  ↓
[Update proposer items: available/listed → in_offer]
  ↓
[Link items via junction tables]
  ↓
[Optionally insert message if service_role]
  ↓
Return offer_id
```

### 7.2 Accepting an Offer
```
User clicks accept
  ↓
accept_trade_offer RPC
  ↓
[Validation: Receiver auth, Pro status, offer pending]
  ↓
[FOR UPDATE locks on profiles (currency)]
  ↓
[Integrity checks: items owned, status correct, currency sufficient]
  ↓
BEGIN TRANSACTION
  ↓
[Update offer status → 'accepted']
  ↓
[Transfer proposer items: user_id → receiver, status → 'available']
  ↓
[Transfer receiver items: user_id → proposer, status → 'available']
  ↓
[Transfer currency: proposer ↔ receiver]
  ↓
[Delete from trade_listing_items]
  ↓
[Log 'accept' interaction]
  ↓
[Update artist progress for both users]
  ↓
COMMIT
```

### 7.3 Item Status Transitions
```
available → listed (create_listing)
available → in_offer (create_offer, first time)
listed → in_offer (create_offer from listing)
in_offer → available (cancel/decline, if no other offers)
in_offer → available (accept, item transferred)
```

---

## 8. Testing Recommendations

### 8.1 Unit Tests
- RPC function validation logic
- Status transition logic
- Currency calculation
- Item ownership checks

### 8.2 Integration Tests
- Full offer creation → acceptance flow
- Multiple offers with same items
- Currency transfer accuracy
- Trigger invalidation on item deletion
- Pro status enforcement

### 8.3 Edge Case Tests
- Accepting offer after item traded away (should fail)
- Accepting offer with insufficient currency (should fail)
- Creating offer with blocked user (should fail)
- Cancelling offer with items in multiple offers (should preserve status)
- Message persistence (iOS vs React Native)

### 8.4 Performance Tests
- Concurrent offer creation
- Concurrent acceptance (race conditions)
- Large number of pending offers
- Trigger performance on bulk updates

---

## 9. Migration History

Key migrations affecting trading:
- `20251203000000_make_trading_pro_only.sql`: Pro requirement, core functions
- `20251208191121_fix_accept_trade_offer_currency_update.sql`: Currency transfer fix
- `20251208192236_mark_invalid_trade_offers_stale.sql`: Invalid offer detection
- `20251208192431_auto_mark_invalid_offers_on_item_change.sql`: Automatic invalidation triggers
- `20251208193402_allow_reusing_items_in_multiple_offers.sql`: Multiple offers support
- `20251208193456_fix_cancel_decline_for_multiple_offers.sql`: Cancel/decline with multiple offers

---

## 10. Recommendations for Review

1. **Message Persistence**: Add client-side `trade_interactions` insert to iOS codebase
2. **Error Messages**: Standardize error message format across all RPC functions
3. **Logging**: Add structured logging for all trade operations (for debugging)
4. **Monitoring**: Add metrics for offer creation, acceptance, decline rates
5. **Documentation**: Add inline comments explaining complex logic (especially status transitions)
6. **Testing**: Add comprehensive test suite covering all edge cases
7. **Performance**: Consider indexing on `trade_offers.status` and `trade_offers.receiver_user_id` for inbox queries
8. **Audit Trail**: Consider adding more detailed audit logging for compliance

---

## 11. Contact & Questions

For questions about this architecture, refer to:
- Migration files in `tune64/supabase/migrations/`
- RPC functions in `tune64/supabase/migrations/20251203000000_make_trading_pro_only.sql`
- Client implementations in `TuneTown/Views/` (iOS) and `tune64/app/` (React Native)
