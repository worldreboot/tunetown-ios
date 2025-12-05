# RLS Security Audit Report
## Comprehensive Security Analysis of Supabase Tables

**Date:** Generated on audit request  
**Status:** Critical security issues identified

---

## Executive Summary

This audit identified **5 tables with RLS completely disabled** (CRITICAL), several tables with overly permissive policies, and multiple tables missing proper access controls. Immediate action required.

---

## Critical Issues (RLS Disabled)

### 1. `artist_tracks` - **CRITICAL: RLS DISABLED**
**Current State:** RLS is disabled, allowing unrestricted access  
**Risk Level:** HIGH  
**Vulnerabilities:**
- Anyone can read, modify, or delete track data
- Could allow manipulation of track metadata, rarity scores, or rankings
- No protection against data tampering

**Recommended RLS Policies:**
- **SELECT:** Allow authenticated users to read tracks (public read access for track data)
- **INSERT/UPDATE/DELETE:** Service role only (tracks should be managed by backend systems)
- **Rationale:** Track data is reference data that should be publicly readable but only modifiable by trusted systems

---

### 2. `track_supply` - **CRITICAL: RLS DISABLED**
**Current State:** RLS is disabled  
**Risk Level:** CRITICAL  
**Vulnerabilities:**
- Anyone can view mint counts (could reveal game economy data)
- Anyone can modify mint counts (could manipulate supply tracking)
- Critical for game economy integrity

**Recommended RLS Policies:**
- **SELECT:** Authenticated users can read (needed for game mechanics)
- **INSERT/UPDATE/DELETE:** Service role only (supply tracking must be immutable by users)
- **Rationale:** Supply data is critical for game economy and must be protected from manipulation

---

### 3. `lootbox_openings` - **CRITICAL: RLS DISABLED**
**Current State:** RLS is disabled  
**Risk Level:** HIGH  
**Vulnerabilities:**
- Anyone can view all lootbox opening history
- Anyone can insert fake opening records
- Privacy violation (users can see others' opening history)
- Could be used to manipulate game statistics

**Recommended RLS Policies:**
- **SELECT:** Users can only view their own openings (`auth.uid() = user_id`)
- **INSERT:** Users can only insert their own openings (with check: `auth.uid() = user_id`)
- **UPDATE/DELETE:** Service role only (prevent tampering with history)
- **Rationale:** Opening history is sensitive user data that must be private

---

### 4. `edge_function_queue` - **CRITICAL: RLS DISABLED**
**Current State:** RLS is disabled  
**Risk Level:** CRITICAL  
**Vulnerabilities:**
- Anyone can view queued edge function calls
- Could expose sensitive payload data
- Anyone can insert malicious queue entries
- Could trigger unauthorized edge function executions

**Recommended RLS Policies:**
- **SELECT:** Service role only (queue data is internal)
- **INSERT/UPDATE/DELETE:** Service role only
- **Rationale:** This is an internal system queue that should never be accessible to end users

---

### 5. `artist_progress_rank_tiers` - **CRITICAL: RLS DISABLED**
**Current State:** RLS is disabled  
**Risk Level:** MEDIUM  
**Vulnerabilities:**
- Anyone can modify rank tier configuration
- Could change completion thresholds
- Could break game progression system

**Recommended RLS Policies:**
- **SELECT:** Authenticated users can read (needed for UI display)
- **INSERT/UPDATE/DELETE:** Service role only (configuration data)
- **Rationale:** Configuration tables should be read-only for users

---

## High Priority Security Issues

### 6. `profiles` - Multiple Security Concerns
**Current State:** Has policies but some issues  
**Issues Found:**
- Users can update their own profile, but need to verify which fields are "safe"
- Service role can update coins (good, but verify this is only used by backend)
- Multiple overlapping SELECT policies (could be simplified)

**Recommended Improvements:**
- **SELECT:** Keep current authenticated read with block filtering (good)
- **UPDATE:** Ensure users can ONLY update safe fields (username, bio, avatar_url, etc.) and NOT:
  - `in_game_currency` (must be service role only)
  - `aux_rating`, `aux_rank`, `aux_stars` (game state, service role only)
  - `subscription_tier`, `pro_tier_expires_at` (billing, service role only)
  - `last_drop_calculated_at`, `last_xp_check_at`, `last_coin_check_at` (system timestamps)
- **INSERT:** Current policy is good (users can only insert their own profile)
- **DELETE:** Should be service role only (or require special permissions)

**Action Required:** Review UPDATE policy to explicitly restrict which columns users can modify

---

### 7. `user_drops` - Potential Data Leakage
**Current State:** Complex policies allowing viewing drops in trades/listings  
**Issues Found:**
- Policy allows viewing drops that are in active listings (good for trade discovery)
- Policy allows viewing drops in trade offers (good)
- Policy allows viewing drops in profile layouts (good)
- **BUT:** Need to verify users can't see drops from blocked users

**Recommended Improvements:**
- Add block filtering to the "viewing relevant drops" policy
- Ensure users can't see drops from users they've blocked or who blocked them
- Verify UPDATE policy only allows safe operations (opening drops, updating trade_status)

---

### 8. `crate_purchases` - Missing Update Protection
**Current State:** Users can insert and view their own purchases  
**Issues Found:**
- No UPDATE policy explicitly defined
- Users might be able to modify purchase records (price_paid, quantity, etc.)
- Could allow refund manipulation

**Recommended Improvements:**
- **UPDATE:** Service role only (purchases are immutable financial records)
- **DELETE:** Service role only
- Keep INSERT and SELECT as-is

---

### 9. `rhythm_game_runs` - Missing Insert Policy
**Current State:** Users can read their own runs  
**Issues Found:**
- No INSERT policy defined
- Users might not be able to insert their own game runs
- Or worse, there might be a default allow that lets anyone insert

**Recommended Improvements:**
- **INSERT:** Users can insert their own runs (with check: `auth.uid() = user_id`)
- **UPDATE/DELETE:** Service role only (prevent score manipulation)
- Keep SELECT as-is

---

### 10. `user_inventory` - Good but Verify Trade Status Updates
**Current State:** Users have full access to own inventory  
**Issues Found:**
- Policy allows users to update `trade_status` field
- Need to ensure users can't manipulate items that are in active trades

**Recommended Improvements:**
- Add check to UPDATE policy: users can't change `trade_status` to 'available' if item is in an active trade offer
- Or better: use a trigger/function to validate trade status changes

---

### 11. `trade_offers` - Deny All Direct Modification
**Current State:** Has "Deny direct modification" policies  
**Issues Found:**
- Multiple "deny all" policies (redundant but safe)
- No INSERT policy for users (offers must be created via edge functions/triggers)
- This is actually GOOD - offers should be created through controlled flows

**Recommended:** Keep as-is, but document that offers are created via edge functions

---

### 12. `trade_offer_drop_items` and `trade_offer_inventory_items` - Deny Direct Modification
**Current State:** Deny all direct modification, allow read for involved parties  
**Issues Found:**
- Good security model
- Items are managed through trade offer creation flows
- **BUT:** Verify that edge functions properly validate ownership before adding items

**Recommended:** Keep policies, but ensure backend validation is robust

---

### 13. `lyrics` - Missing Read Policy
**Current State:** Service role can insert, no other policies  
**Issues Found:**
- No SELECT policy for users
- Users might not be able to read lyrics they should have access to

**Recommended Improvements:**
- **SELECT:** Authenticated users can read lyrics (or make it public if lyrics are public)
- **UPDATE/DELETE:** Service role only

---

### 14. `user_entitlements` - Service Role Only Update
**Current State:** Service role can manage, users can view own  
**Issues Found:**
- Policy says "Service role can manage entitlements" with `qual: false` and `with_check: false`
- This means service role CANNOT manage (the false qual denies everything)
- **This is a BUG!**

**Recommended Fix:**
- Change the service role policy to `qual: true` and `with_check: true`
- Or use `auth.role() = 'service_role'` check

---

### 15. `app_secrets` - Good Security
**Current State:** Service role only  
**Status:** ✅ SECURE - No changes needed

---

### 16. `provider_tokens` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ SECURE - No changes needed

---

### 17. `coin_audit_log` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ SECURE - No changes needed

---

### 18. `coin_reward_queue` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ SECURE - No changes needed

---

### 19. `drop_queue` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ SECURE - No changes needed

---

### 20. `notification_queue` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ SECURE - No changes needed

---

### 21. `reward_payout_queue` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ SECURE - No changes needed

---

### 22. `usage_limits` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ SECURE - No changes needed

---

## Medium Priority Issues

### 23. `artist_crates` - Public Read of Active Crates
**Current State:** Anyone can view active crates  
**Status:** ✅ ACCEPTABLE - This is likely intentional for marketplace visibility

---

### 24. `artists` - Public Read, Edge Function Updates
**Current State:** Public read, edge functions can update  
**Issues Found:**
- Policy allows `anon`, `authenticated`, and `service_role` to update
- This is very permissive - verify edge functions are properly secured

**Recommended:** Review edge function authentication to ensure only authorized functions can update

---

### 25. `base_items` - Multiple Overlapping Policies
**Current State:** Multiple SELECT policies (one for authenticated, one for public)  
**Issues Found:**
- Redundant policies
- "Deny modification" policy is good
- Service role can manage is good

**Recommended:** Consolidate SELECT policies into one

---

### 26. `display_boards` - Good Policies
**Current State:** Authenticated read, users manage own  
**Status:** ✅ GOOD - Policies look secure

---

### 27. `song_comments` - Good with Block Filtering
**Current State:** Authenticated read with block filtering, users manage own  
**Status:** ✅ GOOD - Well secured

---

### 28. `song_comment_likes` - Good Policies
**Current State:** Users manage own likes, no updates allowed  
**Status:** ✅ GOOD - Secure

---

### 29. `user_friendships` - Complex but Secure
**Current State:** Involved parties can view, specific update rules  
**Status:** ✅ GOOD - Well thought out policies

---

### 30. `user_blocks` - Users Manage Own Blocks
**Current State:** Users can manage blocks where they are blocker or blocked  
**Status:** ✅ GOOD - Appropriate for blocking functionality

---

### 31. `user_space_tiles` - Good with Block Filtering
**Current State:** Authenticated read with block filtering, users manage own  
**Status:** ✅ GOOD - Secure

---

### 32. `user_artist_progress` - Service Role Only Modifications
**Current State:** Authenticated read, service role manages  
**Status:** ✅ GOOD - Progress should be system-calculated

---

### 33. `user_badges` - Service Role Only Modifications
**Current State:** Public read, service role manages, users view own  
**Status:** ✅ GOOD - Badges awarded by system

---

### 34. `aux_matchmaking_queue` - Good Restrictions
**Current State:** Users can view own entry, no direct modifications  
**Status:** ✅ GOOD - Queue managed by backend

---

### 35. `aux_matches` and `aux_match_rounds` - Public Read, Service Role Manage
**Current State:** Public read, service role manages  
**Status:** ✅ ACCEPTABLE - Match data can be public for leaderboards

---

### 36. `aux_round_submissions` - Users Manage Own
**Current State:** Users can manage own submissions  
**Status:** ✅ GOOD - Appropriate

---

### 37. `aux_round_votes` - Users Manage Own
**Current State:** Users can manage own votes  
**Status:** ✅ GOOD - Appropriate

---

### 38. `aux_themes` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ GOOD - Configuration data

---

### 39. `badges` - Public Read, Service Role Manage
**Current State:** Public read, service role manages  
**Status:** ✅ GOOD - Appropriate

---

### 40. `content_reports` - Users Can Create, Service Role Manages
**Current State:** Users can create reports, service role manages  
**Status:** ✅ GOOD - Appropriate for moderation system

---

### 41. `crate_drop_pools` - Public Read Active, Service Role Manage
**Current State:** Public read active pools, service role manages  
**Status:** ✅ GOOD - Appropriate

---

### 42. `crate_instances` - Users View Own, Service Role Manages
**Current State:** Users view own, service role manages  
**Status:** ✅ GOOD - Appropriate

---

### 43. `crate_purchase_openings` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ GOOD - Internal tracking

---

### 44. `pending_installs` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ GOOD - Attribution data

---

### 45. `pending_referrals` - Service Role Manages, Users View Own
**Current State:** Service role manages, users view own pending  
**Status:** ✅ GOOD - Appropriate

---

### 46. `referrals` - Service Role Manages, Users View Own
**Current State:** Service role manages, users view own  
**Status:** ✅ GOOD - Appropriate

---

### 47. `appsflyer_attributions` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ GOOD - Attribution data

---

### 48. `spotify_artists`, `spotify_artist_tracks`, `spotify_album_palettes` - Public Read
**Current State:** Public read access  
**Status:** ✅ ACCEPTABLE - Reference data can be public

---

### 49. `track_rhythm_data` - Authenticated Read
**Current State:** Authenticated read  
**Status:** ✅ GOOD - Game data for authenticated users

---

### 50. `deezer_spotify_artist_mapping` - Authenticated Read, Service Role Manage
**Current State:** Authenticated read, service role manages  
**Status:** ✅ GOOD - Appropriate

---

### 51. `artist_discography_cache` - Public Read, Service Role Manage
**Current State:** Public read, service role manages  
**Status:** ✅ GOOD - Cache data can be public

---

### 52. `album_art_palettes` - Authenticated Read, Service Role Manage
**Current State:** Authenticated read, service role manages  
**Status:** ✅ GOOD - Appropriate

---

### 53. `artist_id_mappings` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ GOOD - Internal mapping data

---

### 54. `profile_layouts` - Users Manage Own
**Current State:** Authenticated read, users manage own  
**Status:** ✅ GOOD - Appropriate

---

### 55. `trade_wall_layouts` - Users Manage Own
**Current State:** Users manage own  
**Status:** ✅ GOOD - Appropriate

---

### 56. `trade_listings` - Good with Block Filtering
**Current State:** Authenticated read active listings with block filtering, users manage own  
**Status:** ✅ GOOD - Well secured

---

### 57. `trade_listing_items` - Good Policies
**Current State:** Authenticated read active items, users manage own listing items  
**Status:** ✅ GOOD - Appropriate

---

### 58. `trade_interactions` - Involved Parties Only
**Current State:** Involved parties can read/insert, no direct updates/deletes  
**Status:** ✅ GOOD - Appropriate

---

### 59. `notifications` - Users View Own, Service Role Manages
**Current State:** Users view own, service role manages  
**Status:** ✅ GOOD - Appropriate

---

### 60. `user_usage_tracking` - Users View Own, Service Role Manages
**Current State:** Users view own, service role manages  
**Status:** ✅ GOOD - Appropriate

---

### 61. `user_device_keys` - Service Role Only
**Current State:** Service role only  
**Status:** ✅ GOOD - Security keys should be service-managed

---

## Summary of Required Actions

### Immediate (Critical):
1. ✅ Enable RLS on `artist_tracks` with proper policies
2. ✅ Enable RLS on `track_supply` with proper policies
3. ✅ Enable RLS on `lootbox_openings` with proper policies
4. ✅ Enable RLS on `edge_function_queue` with service role only
5. ✅ Enable RLS on `artist_progress_rank_tiers` with proper policies

### High Priority:
6. ✅ Fix `user_entitlements` service role policy (currently broken)
7. ✅ Add UPDATE restrictions to `profiles` (prevent currency/rating manipulation)
8. ✅ Add UPDATE/DELETE restrictions to `crate_purchases` (service role only)
9. ✅ Add INSERT policy to `rhythm_game_runs` (users can insert own)
10. ✅ Add SELECT policy to `lyrics` (authenticated read)
11. ✅ Review `user_drops` policies for block filtering
12. ✅ Review `user_inventory` UPDATE policy for trade status validation

### Medium Priority:
13. Review `artists` UPDATE policy (verify edge function security)
14. Consolidate redundant `base_items` SELECT policies
15. Review `profiles` UPDATE policy to explicitly list allowed columns

---

## Testing Recommendations

After implementing fixes, test:
1. Unauthenticated users cannot access protected tables
2. Users cannot modify other users' data
3. Users cannot modify system-managed fields (currency, ratings, etc.)
4. Service role can still perform necessary operations
5. Edge functions can still access required data
6. Block filtering works correctly across all tables

---

## Notes

- Many tables have good security practices (service role only for sensitive operations)
- Block filtering is well implemented in several tables (profiles, song_comments, trade_listings)
- Some tables have redundant policies that could be consolidated
- The `user_entitlements` table has a critical bug that needs immediate fixing

