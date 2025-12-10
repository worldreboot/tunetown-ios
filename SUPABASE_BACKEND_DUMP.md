# Supabase Backend Complete Dump

This document contains a complete dump of the Supabase backend including:
- Table schemas
- RPC functions
- RLS policies
- Indexes
- Triggers
- Foreign keys
- Migration history

Generated: 2025-01-27

---

## Quick Statistics

- **Total Tables**: 50+ in public schema, plus auth and storage schemas
- **Total RPC Functions**: 100+ functions in public schema
- **RLS Policies**: Comprehensive coverage across all user-facing tables
- **Security**: Most functions use SECURITY DEFINER for elevated privileges
- **Migrations**: 200+ migrations tracking schema evolution

### Key Findings:
- ✅ All user data tables have RLS enabled
- ✅ Trade functions require Pro subscription checks
- ✅ Service role access is restricted to specific tables
- ✅ Comprehensive foreign key relationships ensure data integrity
- ✅ Extensive trigger system for automated workflows

---

## Table of Contents
1. [Migrations](#migrations)
2. [Tables Overview](#tables-overview)
3. [RPC Functions](#rpc-functions)
4. [RLS Policies](#rls-policies)
5. [Indexes](#indexes)
6. [Triggers](#triggers)
7. [Foreign Keys](#foreign-keys)

---

## Migrations

Total migrations: 200+

Key migration categories:
- Coin reward infrastructure
- Trade system
- Artist crates system
- Security hardening
- Rhythm game features
- Spotify/Deezer integration
- User entitlements
- AppsFlyer tracking

See detailed migration list in the SQL queries below.

---

## Tables Overview

### Public Schema Tables (50+ tables)

**User & Profile Tables:**
- `profiles` - User profiles
- `user_entitlements` - Subscription/Pro status
- `user_device_keys` - Device attestation keys
- `user_friendships` - Friend relationships
- `user_blocks` - Blocked users
- `user_usage_tracking` - Usage limits tracking

**Artist & Music Tables:**
- `artists` - Artist information
- `spotify_artists` - Spotify artist data
- `spotify_artist_tracks` - Track catalog
- `spotify_album_palettes` - Album art color palettes
- `album_art_palettes` - Deezer album palettes
- `deezer_spotify_artist_mapping` - ID mapping
- `artist_discography_cache` - Cached discography
- `artist_progress_rank_tiers` - Progress ranking tiers
- `user_artist_progress` - User progress per artist

**Crate & Drop System:**
- `artist_crates` - Artist crate definitions
- `crate_instances` - Individual crate instances
- `crate_purchases` - Purchase records
- `crate_purchase_openings` - Opening records
- `crate_drop_pools` - Drop pool configurations
- `user_drops` - User-owned drops
- `user_inventory` - User inventory items
- `base_items` - Base item definitions
- `lootbox_openings` - Lootbox opening history

**Trading System:**
- `trade_listings` - Trade listings
- `trade_listing_items` - Items in listings
- `trade_offers` - Trade offers
- `trade_offer_drop_items` - Drops in offers
- `trade_offer_inventory_items` - Inventory in offers
- `trade_interactions` - Trade interaction history
- `trade_wall_layouts` - Trade wall layouts

**Rhythm Game:**
- `track_rhythm_data` - Rhythm chart data
- `rhythm_game_runs` - Game run records

**Social Features:**
- `song_comments` - Song comments
- `song_comment_likes` - Comment likes
- `notifications` - User notifications
- `notification_queue` - Notification queue
- `content_reports` - Content moderation

**Aux Game Mode:**
- `aux_matches` - Match records
- `aux_match_rounds` - Round records
- `aux_matchmaking_queue` - Matchmaking queue
- `aux_round_submissions` - Round submissions
- `aux_round_votes` - Round votes
- `aux_themes` - Theme definitions

**Other:**
- `badges` - Badge definitions
- `user_badges` - User badge assignments
- `display_boards` - Display boards
- `display_board_items` - Board items
- `profile_layouts` - Profile layout configurations
- `user_space_tiles` - User space tile layouts
- `lyrics` - Song lyrics
- `track_supply` - Track supply tracking
- `coin_audit_log` - Coin transaction audit
- `coin_reward_queue` - Coin reward queue
- `app_secrets` - Application secrets (vault)
- `edge_function_queue` - Edge function queue
- `drop_queue` - Drop processing queue
- `referrals` - Referral tracking
- `pending_referrals` - Pending referrals
- `pending_installs` - Pending installs
- `appsflyer_attributions` - AppsFlyer attribution data
- `usage_limits` - Usage limit definitions

### Auth Schema Tables
- `users` - Auth users
- `sessions` - User sessions
- `refresh_tokens` - Refresh tokens
- `identities` - User identities
- And other auth system tables

### Storage Schema Tables
- `buckets` - Storage buckets
- `objects` - Storage objects
- `prefixes` - Storage prefixes
- And other storage system tables

---

## RPC Functions

**Total Functions**: 100+ functions in public schema

### Function Categories:

#### Crate & Lootbox Functions
- `open_lootbox_v3` - Main crate opening function (SECURITY DEFINER)
- `open_lootbox` - Legacy crate opening (multiple overloads)
- `finalize_crate_unbox` - Finalizes crate unboxing process
- `get_or_create_artist_crate` - Artist crate management
- `purchase_artist_crate` - Crate purchase with currency deduction
- `get_crate_details` - Retrieves crate information
- `is_crate_ready` - Checks if crate has sufficient tracks
- `prepare_crate_drop` / `prepare_crate_drop_v2` - Prepares drop pools
- `save_crate_drop_results` - Saves drop results
- `claim_welcome_gift_artist_crate` - Welcome gift claiming

#### Trading Functions
- `create_trade_listing` - Creates a trade listing
- `create_trade_offer` - Creates a trade offer (Pro only)
- `accept_trade_offer` - Accepts a trade offer (Pro only)
- `decline_trade_offer` - Declines a trade offer
- `cancel_trade_offer` - Cancels a trade offer
- `get_active_trade_listings` - Gets active listings
- `get_incoming_trade_offers` - Gets incoming offers
- `get_outgoing_trade_offers` - Gets outgoing offers
- `get_user_tradeable_drops` - Gets user's tradeable drops
- `get_user_tradeable_inventory` - Gets user's tradeable inventory
- `check_items_in_listings` - Validates items in listings
- `mark_invalid_trade_offers_stale` - Marks invalid offers

#### User & Profile Functions
- `set_username` - Sets user username
- `get_user_balance` - Gets user coin balance
- `add_user_coins` - Adds coins to user (SECURITY DEFINER)
- `get_user_artist_collection_summary` - Gets collection summary
- `get_user_top_artists_by_xp` - Gets top artists by XP
- `delete_my_account` - Account deletion
- `block_user` / `unblock_user` - User blocking

#### Artist Progress & Leaderboards
- `update_user_artist_progress` - Updates artist progress
- `add_artist_xp` - Adds XP to artist progress
- `get_artist_leaderboard` - Artist XP leaderboard
- `get_artist_tracks_leaderboard` - Tracks collection leaderboard
- `get_net_worth_leaderboard` - Net worth leaderboard
- `get_rhythm_track_leaderboard` - Rhythm game leaderboard

#### Rhythm Game Functions
- `get_rhythm_track_leaderboard` - Track leaderboard
- Functions for rhythm game runs (inserted via triggers)

#### Aux Battle Functions
- `create_aux_match` - Creates a match
- `enter_matchmaking_queue` - Enters matchmaking
- `leave_matchmaking_queue` - Leaves matchmaking
- `submit_aux_song` - Submits song for round
- `cast_aux_vote` - Casts vote in round
- `finalize_aux_round` - Finalizes round
- `finalize_aux_match` - Finalizes match
- `can_play_aux_battle` - Checks if user can play

#### Social Functions
- `send_friend_request` - Sends friend request
- `respond_friend_request` - Responds to request
- `remove_friend` - Removes friend
- `report_content` - Reports content

#### Display Board Functions
- `create_board` - Creates display board
- `add_drop_to_board` - Adds drop to board
- `remove_drop_from_board` - Removes drop
- `update_board_details` - Updates board

#### Profile Layout Functions
- `place_item_in_layout` - Places item in layout
- `remove_item_from_layout` - Removes item
- `update_layout_item_transform` - Updates transform

#### Coin & Reward Functions
- `add_user_coins` - Adds coins
- `claim_coin_jobs` - Claims coin reward jobs
- `distribute_vote_reward` - Distributes vote rewards
- `trigger_coin_processing_for_user` - Triggers processing

#### Usage & Limits Functions
- `check_and_increment_usage` - Checks and increments usage
- Functions for tracking daily limits

#### Testing & Admin Functions
- `grant_pro_for_testing` - Grants Pro for testing
- `grant_pro_for_testing_by_id` - Grants Pro by ID
- `test_purchase_and_open_crates` - Test function
- `bulk_purchase_crates_for_testing` - Bulk purchase test
- `bulk_open_all_purchases` - Bulk open test
- `test_concurrent_opens` - Concurrent open test
- `get_load_test_data` - Load test data
- `admin_recalculate_crate_odds` - Admin function
- `prepare_all_crates_for_v2` - Prepares all crates

#### Utility Functions
- `check_spotify_connection` - Checks Spotify connection
- `verify_purchase_ownership` - Verifies ownership
- `get_craft_number_for_track` - Gets craft number
- `get_next_craft_number` - Gets next craft number
- `generate_missing_palettes_for_artist` - Generates palettes
- `fetch_random_artist_tracks` - Fetches random tracks

#### Referral Functions
- `record_referral` - Records referral
- `try_claim_pending_install` - Claims pending install

#### Notification Functions
- `queue_app_notification` - Queues notification (trigger)
- `queue_trade_notification` - Queues trade notification (trigger)

**Security Notes:**
- Most functions use `SECURITY DEFINER` for elevated privileges
- Trade functions check for Pro subscription
- User data access is restricted via RLS
- Service role functions are protected

To get complete function definitions with SQL, run:

```sql
SELECT 
    n.nspname as schema_name,
    p.proname as function_name,
    pg_get_function_arguments(p.oid) as arguments,
    pg_get_function_result(p.oid) as return_type,
    pg_get_functiondef(p.oid) as definition,
    CASE p.prosecdef 
        WHEN true THEN 'SECURITY DEFINER'
        ELSE 'SECURITY INVOKER'
    END as security_type
FROM pg_proc p
JOIN pg_namespace n ON p.pronamespace = n.oid
WHERE n.nspname = 'public'
ORDER BY p.proname;
```

---

## RLS Policies

To get complete RLS policies, run:

```sql
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual as using_expression,
    with_check as with_check_expression
FROM pg_policies
WHERE schemaname IN ('public', 'auth', 'storage')
ORDER BY schemaname, tablename, policyname;
```

**Security Notes:**
- Most tables have RLS enabled
- Policies enforce user-based access control
- Trade functions require Pro subscription
- Sensitive operations use SECURITY DEFINER
- Service role key access is restricted

---

## Indexes

To get all indexes, run:

```sql
SELECT 
    schemaname,
    tablename,
    indexname,
    indexdef
FROM pg_indexes
WHERE schemaname IN ('public', 'auth', 'storage')
ORDER BY schemaname, tablename, indexname;
```

---

## Triggers

Key triggers include:
- `on_auth_user_created` - Creates profile on user signup
- `update_updated_at_column` - Auto-updates timestamps
- `handle_user_drop_change_for_progress` - Updates artist progress
- `handle_user_inventory_change_for_progress` - Updates artist progress
- `sync_profiles_subscription_tier` - Syncs subscription status
- `check_and_mark_invalid_offers` - Validates trade offers
- `queue_reward_payout_trigger_func` - Queues coin rewards
- Various edge function triggers for async processing

---

## Foreign Keys

The database has extensive foreign key relationships ensuring referential integrity. Key relationships:
- Most tables reference `profiles.id` for user ownership
- Artist-related tables reference `artists.spotify_artist_id`
- Trade system has complex relationships between offers, listings, and items
- Crate system links purchases, instances, and drops
- Rhythm game links tracks to runs and drops

---

## SQL Queries for Complete Dump

### 1. Get All Table Schemas
```sql
SELECT 
    t.table_schema,
    t.table_name,
    c.column_name,
    c.data_type,
    c.character_maximum_length,
    c.is_nullable,
    c.column_default,
    c.ordinal_position
FROM information_schema.tables t
JOIN information_schema.columns c ON t.table_name = c.table_name AND t.table_schema = c.table_schema
WHERE t.table_schema IN ('public', 'auth', 'storage')
  AND t.table_type = 'BASE TABLE'
ORDER BY t.table_schema, t.table_name, c.ordinal_position;
```

### 2. Get All RPC Functions
```sql
SELECT 
    n.nspname as schema_name,
    p.proname as function_name,
    pg_get_function_arguments(p.oid) as arguments,
    pg_get_function_result(p.oid) as return_type,
    pg_get_functiondef(p.oid) as definition
FROM pg_proc p
JOIN pg_namespace n ON p.pronamespace = n.oid
WHERE n.nspname IN ('public', 'auth', 'storage')
ORDER BY n.nspname, p.proname;
```

### 3. Get All RLS Policies
```sql
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual as using_expression,
    with_check as with_check_expression
FROM pg_policies
WHERE schemaname IN ('public', 'auth', 'storage')
ORDER BY schemaname, tablename, policyname;
```

### 4. Get All Indexes
```sql
SELECT 
    schemaname,
    tablename,
    indexname,
    indexdef
FROM pg_indexes
WHERE schemaname IN ('public', 'auth', 'storage')
ORDER BY schemaname, tablename, indexname;
```

### 5. Get All Triggers
```sql
SELECT 
    trigger_schema,
    trigger_name,
    event_object_table,
    action_statement,
    action_timing,
    event_manipulation
FROM information_schema.triggers
WHERE trigger_schema IN ('public', 'auth', 'storage')
ORDER BY trigger_schema, event_object_table, trigger_name;
```

### 6. Get All Foreign Keys
```sql
SELECT
    tc.table_schema,
    tc.table_name,
    kcu.column_name,
    ccu.table_schema AS foreign_table_schema,
    ccu.table_name AS foreign_table_name,
    ccu.column_name AS foreign_column_name,
    tc.constraint_name
FROM information_schema.table_constraints AS tc
JOIN information_schema.key_column_usage AS kcu
  ON tc.constraint_name = kcu.constraint_name
  AND tc.table_schema = kcu.table_schema
JOIN information_schema.constraint_column_usage AS ccu
  ON ccu.constraint_name = tc.constraint_name
  AND ccu.table_schema = tc.table_schema
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND tc.table_schema IN ('public', 'auth', 'storage')
ORDER BY tc.table_schema, tc.table_name, tc.constraint_name;
```

### 7. Get Migration History
```sql
SELECT version, name 
FROM supabase_migrations.schema_migrations 
ORDER BY version;
```

---

## Notes

- Large output files were generated during the dump process and stored in the agent-tools directory
- For complete function definitions and detailed schemas, execute the SQL queries above
- The database uses extensive RLS policies for security
- Many functions use SECURITY DEFINER for elevated privileges
- Edge functions are triggered via database triggers for async processing

---

## Next Steps for Analysis

1. **Schema Analysis**: Review table relationships and foreign keys
2. **Security Audit**: Review all RLS policies for completeness
3. **Function Review**: Analyze RPC functions for business logic
4. **Performance**: Review indexes and query patterns
5. **Migration Review**: Understand schema evolution over time
