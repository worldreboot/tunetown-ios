# Step-by-Step Implementation Plan: HomeView Parity with React Native

This document outlines a comprehensive plan to implement all functionality from `Home.tsx` into `HomeView.swift` to achieve feature parity.

## Overview
- **Total Steps**: ~85 implementation steps
- **Estimated Complexity**: High
- **Dependencies**: Supabase Swift SDK, SwiftUI, Combine

---

## Phase 1: Foundation & Data Models (Steps 1-15)

### Step 1: Create Drop Models
**File**: `TuneTown/Models/DropModels.swift`
- Create `Drop` struct matching React Native interface
- Create `UnopenedDrop` struct
- Create `OpenedDrop` struct
- Add Codable conformance with proper CodingKeys
- Include all fields: id, user_id, spotify_track_id, track_name, artist_name, album_name, image_url, spotify_popularity, rarity_tier, source_data, dropped_at, is_opened

### Step 2: Create Crate Models
**File**: `TuneTown/Models/CrateModels.swift`
- Create `ArtistCrate` struct (id, artist_name, artist_spotify_id, price, drop_count, image_url)
- Create `CratePurchase` struct (id, crate_id, quantity, remaining_quantity, price_paid, purchased_at, artist_image_url, is_opened, opened_at, drop_pool_generated_at, predetermined_drop_data, drop_pool_data)
- Create `PurchasedCrate` struct for UI (combines purchase + crate data)
- Create `CrateDrop` struct (for drop pool items)
- Add nested structs for predetermined drops
- Add Codable conformance

### Step 3: Create Trade Wall Models
**File**: `TuneTown/Models/TradeWallModels.swift`
- Create `TradeProfileCard` struct
- Create `PlacedItem` struct (enum for type: card, image, text, rectangle)
- Create `SavedLayoutItem` struct
- Create `TradeWallLayout` struct
- Add all positioning and styling properties

### Step 4: Create Top Artists Models
**File**: `TuneTown/Models/TopArtistsModels.swift`
- Create `TopArtist` struct (name, id, image_url, xp, has_badge, badge_id, level)
- Create `ArtistBadge` struct if needed
- Add Codable conformance

### Step 5: Extend UserProfile Model
**File**: `TuneTown/Models/UserProfile.swift`
- Add missing fields: subscription_tier, aux_rank, aux_rank_tier, lastfm_username
- Ensure all fields match React Native profile structure
- Update CodingKeys

### Step 6: Create Response Wrappers
**File**: `TuneTown/Models/ResponseWrappers.swift`
- Create `SupabaseResponse<T>` generic wrapper
- Create `RPCResponse<T>` for RPC call responses
- Create error response structs
- Add helper methods for parsing

### Step 7: Create View Models
**File**: `TuneTown/ViewModels/HomeViewModel.swift`
- Create `@Published` properties for all state
- Create Combine publishers for async operations
- Implement state management pattern
- Add loading/error states

### Step 8: Create Supabase Service Layer
**File**: `TuneTown/Services/SupabaseService.swift`
- Create service class for all Supabase operations
- Implement query builders
- Add RPC call methods
- Add error handling utilities
- Add response parsing helpers

### Step 9: Create Drop Service
**File**: `TuneTown/Services/DropService.swift`
- Implement `fetchUnopenedDrops(userId:page:limit:)` async function
- Implement `fetchOpenedDrops(userId:page:limit:)` async function
- Implement `openDrop(dropId:userId:)` async function
- Add pagination support
- Add caching logic

### Step 10: Create Crate Service
**File**: `TuneTown/Services/CrateService.swift`
- Implement `fetchPurchasedCrates(userId:)` async function
- Implement `getOrCreateArtistCrate(artistSpotifyId:artistName:price:dropCount:artistImageUrl:)` async function
- Implement `purchaseArtistCrate(crateId:quantity:artistImageUrl:)` async function
- Implement `prepareCrateDrop(purchaseId:crateId:)` async function
- Implement `finalizeCrateUnbox(purchaseId:crateId:)` async function
- Add proper error handling for each

### Step 11: Create Artist Search Service
**File**: `TuneTown/Services/ArtistSearchService.swift`
- Implement Deezer API integration
- Create `searchArtists(query:)` async function
- Parse Deezer API responses
- Map to `ArtistCrate` format
- Add error handling and rate limiting

### Step 12: Create Trade Wall Service
**File**: `TuneTown/Services/TradeWallService.swift`
- Implement `fetchTradeWallLayout(userId:)` async function
- Implement layout parsing and reconstruction
- Add card details fetching
- Implement scaling logic for different screen sizes

### Step 13: Create Top Artists Service
**File**: `TuneTown/Services/TopArtistsService.swift`
- Implement `fetchTopArtists(userId:)` async function
- Call `get_user_top_artists_by_xp` RPC
- Fetch artist images from artists table
- Fetch user badges
- Calculate levels from XP
- Sort and format results

### Step 14: Create Profile Service
**File**: `TuneTown/Services/ProfileService.swift`
- Implement `fetchUserProfile(userId:)` async function
- Implement `updateAvatar(userId:imageData:)` async function
- Implement `checkLastfmConnection(userId:)` async function
- Add image upload to Supabase storage
- Handle avatar URL updates

### Step 15: Create Image Service
**File**: `TuneTown/Services/ImageService.swift`
- Implement image loading and caching
- Add async image loading utilities
- Implement image picker integration
- Add base64 encoding/decoding
- Handle image compression

---

## Phase 2: UI Components (Steps 16-35)

### Step 16: Create CurrencyDisplay Component
**File**: `TuneTown/Views/Components/CurrencyDisplay.swift`
- Match React Native CurrencyDisplay functionality
- Support different sizes (small, medium, large)
- Add icon display option
- Implement proper font rendering (MonumentExtended)
- Add centered/left-aligned options

### Step 17: Create Tooltip Component
**File**: `TuneTown/Views/Components/TooltipView.swift`
- Create reusable tooltip with arrow
- Support different colors (gold, purple)
- Add animation support
- Add dismissible functionality
- Position above/below target

### Step 18: Create CrateItemView Component
**File**: `TuneTown/Views/Components/CrateItemView.swift`
- Display crate with artist image background
- Show crate icon overlay
- Add unboxing indicator
- Handle tap navigation
- Show loading state

### Step 19: Create DropRevealModal
**File**: `TuneTown/Views/Modals/DropRevealModal.swift`
- Create full-screen modal
- Display drop card with animation
- Show track name, artist, album
- Add "Next Drop" button
- Add close functionality
- Implement reveal animation

### Step 20: Create UnopenedDropsModal
**File**: `TuneTown/Views/Modals/UnopenedDropsModal.swift`
- Display list of unopened drops
- Show rarity indicators
- Add open drop functionality
- Add navigation between drops
- Show drop count

### Step 21: Create GetSongsModal (Shop)
**File**: `TuneTown/Views/Modals/GetSongsModal.swift`
- Create bottom sheet modal
- Add search bar with Deezer integration
- Display artist crate list
- Show currency display in header
- Add close button
- Implement search debouncing
- Show loading/empty states

### Step 22: Create PurchaseConfirmationModal
**File**: `TuneTown/Views/Modals/PurchaseConfirmationModal.swift`
- Display selected crate with image
- Show price calculation
- Add quantity selector (+/- buttons)
- Show max affordable quantity
- Add insufficient funds warning
- Implement purchase button
- Add cancel button
- Show processing state

### Step 23: Create NotificationBanner Component
**File**: `TuneTown/Views/Components/NotificationBanner.swift`
- Display unopened drops count
- Add tap to navigate
- Show badge with count
- Add dismissible option

### Step 24: Create TopArtistsSection Component
**File**: `TuneTown/Views/Components/TopArtistsSection.swift`
- Display horizontal scroll of top artists
- Show artist images
- Display XP and level
- Show badge indicators
- Add tap navigation

### Step 25: Create TradeWallDisplay Component
**File**: `TuneTown/Views/Components/TradeWallDisplay.swift`
- Render placed items on canvas
- Support cards, images, text, rectangles
- Implement scaling and rotation
- Add tap to navigate to trade profile
- Handle empty state

### Step 26: Create AppHeader Component
**File**: `TuneTown/Views/Components/AppHeader.swift` (if not exists)
- Display avatar with tap handler
- Show aux rating
- Show currency
- Show card count
- Add settings button
- Match React Native styling

### Step 27: Create LoadingIndicator Component
**File**: `TuneTown/Views/Components/LoadingIndicator.swift`
- Reusable loading spinner
- Support different sizes
- Add custom colors
- Show with text option

### Step 28: Create EmptyStateView Component
**File**: `TuneTown/Views/Components/EmptyStateView.swift`
- Generic empty state component
- Support icon, title, message
- Reusable across modals

### Step 29: Create SearchBar Component
**File**: `TuneTown/Views/Components/SearchBar.swift`
- Text input with search icon
- Clear button
- Placeholder text
- Debounced search
- Styled to match design

### Step 30: Create QuantitySelector Component
**File**: `TuneTown/Views/Components/QuantitySelector.swift`
- +/- buttons
- Text input for direct entry
- Max quantity display
- Disabled states
- Styled buttons with gradients

### Step 31: Create ArtistCrateCard Component
**File**: `TuneTown/Views/Components/ArtistCrateCard.swift`
- Display artist image
- Show crate icon overlay
- Display artist name
- Show price
- Add tap handler

### Step 32: Create ErrorAlert Component
**File**: `TuneTown/Views/Components/ErrorAlert.swift`
- Reusable error display
- Support different error types
- Add retry functionality
- Match React Native Alert styling

### Step 33: Create AvatarPicker Component
**File**: `TuneTown/Views/Components/AvatarPicker.swift`
- Image picker integration
- Crop to square
- Preview selected image
- Upload functionality
- Loading state

### Step 34: Create GradientButton Component
**File**: `TuneTown/Views/Components/GradientButton.swift`
- Reusable gradient button
- Support custom gradients
- Disabled state
- Loading state
- Icon + text support

### Step 35: Create HoverAnimation Modifier
**File**: `TuneTown/Views/Modifiers/HoverAnimationModifier.swift`
- SwiftUI animation modifier
- Vertical hover effect
- Configurable duration
- Repeat forever

---

## Phase 3: Core HomeView Implementation (Steps 36-55)

### Step 36: Add All State Variables
**File**: `TuneTown/Views/HomeView.swift`
- Add @State for all UI state (modals, tooltips, etc.)
- Add @StateObject for ViewModel
- Add @Published properties in ViewModel
- Initialize all default values

### Step 37: Implement Profile Loading
**File**: `TuneTown/Views/HomeView.swift`
- Call ProfileService.fetchUserProfile on appear
- Update all profile-related state
- Handle loading and error states
- Refresh on focus

### Step 38: Implement Drop Loading
**File**: `TuneTown/Views/HomeView.swift`
- Call DropService.fetchUnopenedDrops on appear
- Call DropService.fetchOpenedDrops on appear
- Update drop counts
- Handle pagination
- Refresh on focus

### Step 39: Implement Crate Loading
**File**: `TuneTown/Views/HomeView.swift`
- Call CrateService.fetchPurchasedCrates on appear
- Parse complex nested query response
- Handle multi-crate purchases
- Track unboxed crates
- Refresh on focus

### Step 40: Implement Trade Wall Loading
**File**: `TuneTown/Views/HomeView.swift`
- Call TradeWallService.fetchTradeWallLayout
- Reconstruct placed items
- Load card details
- Calculate scaling
- Handle empty state

### Step 41: Implement Top Artists Loading
**File**: `TuneTown/Views/HomeView.swift`
- Call TopArtistsService.fetchTopArtists
- Display in TopArtistsSection
- Handle loading state
- Refresh when profile loads

### Step 42: Implement Last.fm Check
**File**: `TuneTown/Views/HomeView.swift`
- Call ProfileService.checkLastfmConnection
- Update connection status
- Show/hide connection banner (if needed)

### Step 43: Implement Drop Opening
**File**: `TuneTown/Views/HomeView.swift`
- Call DropService.openDrop
- Show DropRevealModal
- Handle next drop navigation
- Update drop counts
- Refresh lists

### Step 44: Implement Artist Search
**File**: `TuneTown/Views/HomeView.swift`
- Integrate ArtistSearchService in GetSongsModal
- Debounce search input
- Display search results
- Handle loading/empty states
- Clear search on close

### Step 45: Implement Crate Purchase Flow
**File**: `TuneTown/Views/HomeView.swift`
- Show PurchaseConfirmationModal
- Handle quantity selection
- Validate funds
- Call CrateService.getOrCreateArtistCrate
- Call CrateService.purchaseArtistCrate
- Update currency
- Refresh crates list
- Show success/error alerts

### Step 46: Implement Crate Unboxing
**File**: `TuneTown/Views/HomeView.swift`
- Call CrateService.prepareCrateDrop
- Call CrateService.finalizeCrateUnbox
- Show unboxing indicator
- Display success alert with drop info
- Refresh crates list
- Track unboxed individual crates

### Step 47: Implement Avatar Upload
**File**: `TuneTown/Views/HomeView.swift`
- Integrate AvatarPicker
- Call ProfileService.updateAvatar
- Show upload progress
- Update avatar URL
- Handle errors

### Step 48: Implement Tooltip Logic
**File**: `TuneTown/Views/HomeView.swift`
- Show zero coins tooltip when currency = 0
- Show 100 coins tooltip when currency = 100
- Show crates tooltip when crates exist
- Handle dismiss
- Reset on currency change

### Step 49: Implement Animations
**File**: `TuneTown/Views/HomeView.swift`
- Add hover animation to app icon
- Add tooltip animations
- Add modal transitions
- Add loading animations
- Match React Native timing

### Step 50: Implement Navigation
**File**: `TuneTown/Views/HomeView.swift`
- Navigate to rhythm game
- Navigate to crate details
- Navigate to trade profile
- Navigate to receive drops
- Navigate to battle hub
- Use NavigationLink or router

### Step 51: Implement Modal Management
**File**: `TuneTown/Views/HomeView.swift`
- Manage all modal visibility states
- Handle modal stacking
- Close modals properly
- Restore shop modal after purchase

### Step 52: Implement Error Handling
**File**: `TuneTown/Views/HomeView.swift`
- Show error alerts for all operations
- Handle network errors
- Handle authentication errors
- Handle insufficient funds
- Handle validation errors

### Step 53: Implement Refresh Logic
**File**: `TuneTown/Views/HomeView.swift`
- Refresh on view appear
- Refresh after purchases
- Refresh after unboxing
- Refresh after drop opening
- Use Combine or async/await

### Step 54: Implement Currency Updates
**File**: `TuneTown/Views/HomeView.swift`
- Update currency after purchase
- Update currency from RPC response
- Fallback to profile refresh
- Show currency changes

### Step 55: Implement Focus/Appear Logic
**File**: `TuneTown/Views/HomeView.swift`
- Refresh data on view appear
- Handle app foreground
- Refresh drops and crates
- Update currency

---

## Phase 4: Advanced Features (Steps 56-70)

### Step 56: Implement Multi-Crate Purchase Handling
**File**: `TuneTown/Views/HomeView.swift`
- Split purchases with quantity > 1 into individual crates
- Track unboxed individual crates
- Handle remaining_quantity properly
- Display all unboxed crates

### Step 57: Implement Crate Details Navigation
**File**: `TuneTown/Views/HomeView.swift`
- Pass crate_id and purchase_id
- Navigate to CrateDetailsView
- Handle deep linking

### Step 58: Implement Drop Pool Logic
**File**: `TuneTown/Services/CrateService.swift`
- Parse drop_pool_data
- Parse predetermined_drop_data
- Handle pool generation
- Store pool in purchase

### Step 59: Implement Image Loading & Caching
**File**: `TuneTown/Services/ImageService.swift`
- Cache artist images
- Cache drop images
- Cache avatar images
- Use AsyncImage with caching
- Handle loading states

### Step 60: Implement Debounced Search
**File**: `TuneTown/Views/Modals/GetSongsModal.swift`
- Use Combine debounce
- Cancel previous searches
- Show loading during search
- Clear results on empty query

### Step 61: Implement Quantity Validation
**File**: `TuneTown/Views/Modals/PurchaseConfirmationModal.swift`
- Validate quantity > 0
- Validate quantity <= max affordable
- Validate sufficient funds
- Show warnings
- Disable purchase button

### Step 62: Implement Purchase State Management
**File**: `TuneTown/Views/HomeView.swift`
- Track purchasing state
- Disable UI during purchase
- Show processing indicator
- Handle purchase completion
- Handle purchase errors

### Step 63: Implement Unboxing State Management
**File**: `TuneTown/Views/HomeView.swift`
- Track unboxing per crate
- Show unboxing indicator
- Disable unbox during process
- Handle unbox completion
- Handle unbox errors

### Step 64: Implement RPC Error Handling
**File**: `TuneTown/Services/CrateService.swift`
- Parse RPC error responses
- Handle "Unauthorized" errors
- Handle "Insufficient funds" errors
- Handle "User profile not found" errors
- Return user-friendly messages

### Step 65: Implement Complex Supabase Queries
**File**: `TuneTown/Services/CrateService.swift`
- Implement nested select for crate_purchases
- Join with artist_crates table
- Parse JSON fields (drop_pool_data, predetermined_drop_data)
- Handle null values
- Map to PurchasedCrate structs

### Step 66: Implement Trade Wall Scaling
**File**: `TuneTown/Services/TradeWallService.swift`
- Calculate scale factors (scaleX, scaleY)
- Normalize coordinates
- Handle different screen sizes
- Maintain aspect ratios

### Step 67: Implement Card Details Fetching
**File**: `TuneTown/Services/TradeWallService.swift`
- Fetch card details for card items
- Map card IDs to TradeProfileCard
- Handle missing cards
- Cache card details

### Step 68: Implement Level Calculation
**File**: `TuneTown/Services/TopArtistsService.swift`
- Implement getLevelFromXP function
- Calculate levels for all artists
- Sort by level and badges

### Step 69: Implement Badge Logic
**File**: `TuneTown/Services/TopArtistsService.swift`
- Fetch user badges
- Map badges to artists
- Determine highest badge per artist
- Show badge indicators

### Step 70: Implement Rhythm Chart Generation
**File**: `TuneTown/Services/DropService.swift`
- Trigger rhythm chart generation after drop open
- Call ensureRhythmChartExists equivalent
- Handle in background
- Don't block UI

---

## Phase 5: UI Polish & Animations (Steps 71-80)

### Step 71: Match React Native Styling
**File**: `TuneTown/Views/HomeView.swift`
- Match colors exactly
- Match fonts (MonumentExtended)
- Match spacing and padding
- Match border radius
- Match shadows and effects

### Step 72: Implement Gradient Backgrounds
**File**: `TuneTown/Views/HomeView.swift`
- Add LinearGradient for buttons
- Match gradient colors
- Match gradient directions
- Add to Get Songs button

### Step 73: Implement Blur Effects
**File**: `TuneTown/Views/Components/AppHeader.swift`
- Add blur view for header
- Match blur intensity
- Match tint color
- Add border styling

### Step 74: Implement Modal Animations
**File**: `TuneTown/Views/Modals/*.swift`
- Add slide-up animation
- Match React Native timing
- Add backdrop fade
- Add handle indicator

### Step 75: Implement Tooltip Animations
**File**: `TuneTown/Views/Components/TooltipView.swift`
- Add hover animation
- Match React Native timing (1-2 seconds)
- Add easeInOut curve
- Add repeat forever

### Step 76: Implement Loading States
**File**: `TuneTown/Views/HomeView.swift`
- Show loading for all async operations
- Match loading indicator style
- Show loading text where needed
- Disable interactions during loading

### Step 77: Implement Empty States
**File**: `TuneTown/Views/HomeView.swift`
- Show empty state for crates
- Show empty state for drops
- Show empty state for search
- Match React Native empty state design

### Step 78: Implement Safe Area Handling
**File**: `TuneTown/Views/HomeView.swift`
- Use safe area insets
- Add padding for bottom tab bar
- Handle notch and home indicator
- Match React Native safe area behavior

### Step 79: Implement Keyboard Avoidance
**File**: `TuneTown/Views/Modals/GetSongsModal.swift`
- Use KeyboardAvoidingView equivalent
- Adjust modal height
- Scroll content when needed
- Dismiss keyboard on tap outside

### Step 80: Implement Haptic Feedback
**File**: `TuneTown/Views/HomeView.swift`
- Add haptic feedback for purchases
- Add haptic feedback for unboxing
- Add haptic feedback for button taps
- Match iOS patterns

---

## Phase 6: Testing & Edge Cases (Steps 81-85)

### Step 81: Test All Error Scenarios
- Test network failures
- Test authentication errors
- Test insufficient funds
- Test invalid quantities
- Test missing data
- Test RPC failures

### Step 82: Test Edge Cases
- Test zero currency
- Test exactly 100 currency
- Test large quantities
- Test empty lists
- Test rapid interactions
- Test modal stacking

### Step 83: Test Data Refresh
- Test refresh on appear
- Test refresh after purchase
- Test refresh after unbox
- Test refresh after drop open
- Test concurrent refreshes

### Step 84: Test Navigation
- Test all navigation paths
- Test deep linking
- Test back navigation
- Test modal dismissal
- Test state preservation

### Step 85: Performance Optimization
- Optimize image loading
- Optimize list rendering
- Add pagination properly
- Cache API responses
- Reduce unnecessary refreshes
- Profile memory usage

---

## Implementation Order Recommendations

### Week 1: Foundation (Steps 1-15)
- Focus on data models and services
- Get Supabase integration working
- Test basic queries

### Week 2: Core Features (Steps 16-55)
- Build UI components
- Implement core functionality
- Get basic flow working

### Week 3: Advanced Features (Steps 56-70)
- Add complex features
- Handle edge cases
- Polish interactions

### Week 4: Polish & Testing (Steps 71-85)
- Match styling exactly
- Add animations
- Test thoroughly
- Fix bugs

---

## Key Dependencies to Add

1. **Supabase Swift SDK**
   ```swift
   // Package.swift or Xcode
   .package(url: "https://github.com/supabase/supabase-swift", from: "2.0.0")
   ```

2. **Combine Framework** (Built-in)
   - For reactive state management
   - For debouncing search

3. **SwiftUI** (Built-in)
   - For all UI components

4. **Foundation** (Built-in)
   - For networking, JSON, etc.

---

## Critical Implementation Notes

1. **Supabase Queries**: The React Native version uses complex nested selects. In Swift, you'll need to:
   - Use `.select()` with nested syntax
   - Parse JSON fields manually
   - Handle optional values carefully

2. **RPC Calls**: All RPC functions must match exactly:
   - `get_or_create_artist_crate`
   - `purchase_artist_crate`
   - `prepare_crate_drop`
   - `finalize_crate_unbox`
   - `get_user_top_artists_by_xp`

3. **State Management**: Use Combine or async/await for reactive updates. Consider using a ViewModel pattern.

4. **Image Handling**: Use AsyncImage with proper caching. Handle loading and error states.

5. **Error Messages**: Match React Native error messages exactly for consistency.

6. **Animations**: Match React Native animation timings and curves exactly.

7. **Fonts**: Ensure MonumentExtended font is properly loaded and used.

---

## Success Criteria

✅ All features from React Native Home.tsx are implemented
✅ UI matches React Native design exactly
✅ All API calls work correctly
✅ Error handling is comprehensive
✅ Animations match React Native
✅ Performance is acceptable
✅ Edge cases are handled
✅ Code is maintainable and well-structured

---

## Estimated Timeline

- **Minimum**: 4 weeks (1 developer, full-time)
- **Realistic**: 6-8 weeks (1 developer, part-time or with testing)
- **With Polish**: 8-10 weeks (including thorough testing and refinement)

---

## Next Steps

1. Review this plan with the team
2. Set up project dependencies
3. Create feature branch
4. Start with Phase 1 (Foundation)
5. Test incrementally
6. Review and iterate

