# CardView Parity Gap Analysis

**Document Created:** 2025-01-20  
**Components Compared:**
- **React Native:** `components/SkiaDropCard.tsx` (1,917 lines)
- **Native iOS:** `TuneTown/Views/CardView.swift` (140 lines)

## Executive Summary

The native iOS `CardView.swift` is **NOT at parity** with the React Native `SkiaDropCard.tsx` component. The implementation is a minimal baseline that covers only basic card display functionality, missing all advanced visual features, animations, and interactive elements.

### Parity Metrics

| Category | Parity Score | Notes |
|----------|-------------|-------|
| **Core Structure** | 80% | Basic layout (image, title, artist) present |
| **Visual Effects** | 10% | Only basic background/border colors |
| **Text Handling** | 15% | Single-line truncation only |
| **Animations** | 5% | Only press scale effect |
| **Interactive Features** | 0% | No 3D gestures, no advanced interactions |
| **Premium Features** | 0% | No craft badges, no shimmer effects |
| **Overall Parity** | **~20%** | Significant gap in visual polish and features |

---

## Detailed Feature Comparison

### 1. ❌ Animated Shimmering Borders

**React Native Implementation:**
- Uses Metal shader (GLSL) via Skia RuntimeEffect for animated borders
- Supports 4 border types: `gold`, `silver`, `bronze`, `epic`
- Dynamic wave animations with rotation and shimmer effects
- Different animation speeds per tier:
  - Gold: 2.0 wave speed, 0.4 rotation speed
  - Silver: 1.5 wave speed, 0.3 rotation speed
  - Bronze: 0.3 wave speed, 0.1 rotation speed
  - Epic: 3.0 wave speed, 0.5 rotation speed (currently disabled, treated as gold)
- Density variations: Gold (4.0), Silver (2.0), Bronze (1.0)
- Custom color palettes per tier with highlight effects

**iOS Implementation:**
- Static solid color border from `albumArtPalettes.borderColor`
- Fixed 2px stroke width
- No animations, no shimmer, no tier-specific styling
- No border type differentiation

**Impact:** **HIGH** - This is one of the most visually distinctive features. Cards look static and unpolished without animated borders.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 365-503 (shader source), 1799-1807 (border rendering)
- iOS: `TuneTown/Views/CardView.swift` lines 32-40 (static border)

**Implementation Notes:**
- Would require Metal shaders or SwiftUI Canvas with custom drawing
- Could use `CAEmitterLayer` or `CAGradientLayer` with animations as simpler alternative
- Full parity would need shader compilation at runtime

---

### 2. ❌ Craft Number Display & Premium Badges

**React Native Implementation:**
- Displays craft number (e.g., `#1`, `#2`, `#3`) in top-right corner with protrusion beyond card edge
- Premium badges for craft numbers 1, 2, 3:
  - **#1 (Gold):** Gradient `['#FFF3B0', '#E9C46A']`, glow `rgba(255, 223, 87, 0.85)`
  - **#2 (Silver):** Gradient `['#F2F2F5', '#C5C6CC']`, glow `rgba(220, 220, 230, 0.85)`
  - **#3 (Bronze):** Gradient `['#F6C28B', '#D9985F']`, glow `rgba(217, 161, 113, 0.7)`
- Animated glow with pulsing effect (0.4-1.0 opacity, 1.0-1.12 scale)
- Shimmer effect overlay on badge
- Text gradient for premium craft titles/artists
- Badge positioning: Protrudes 8px right and 8px top beyond card bounds
- Dynamic font sizing: `cardWidth * 0.06`

**iOS Implementation:**
- `craftNumber` is in `UserCard` model but **not rendered** anywhere
- No badge UI, no premium styling, no visual indication of craft numbers
- Data exists but is completely hidden from user

**Impact:** **CRITICAL** - Premium craft numbers (#1, #2, #3) are significant collectibles with special value. Users cannot see or appreciate these special cards on iOS.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 60-90 (premium styles), 1511-1578 (craft number rendering), 1689-1792 (premium badge rendering)
- iOS: `TuneTown/Models/UserCard.swift` line 9 (craftNumber property exists but unused)

**Implementation Notes:**
- Straightforward to implement in SwiftUI
- Can use `ZStack` with absolute positioning for protrusion
- Use `LinearGradient` for premium badge backgrounds
- `Animation.repeatForever()` for glow pulsing

---

### 3. ❌ Advanced Text Handling

**React Native Implementation:**
- **Multi-line text wrapping:** Up to 3 lines for title, 2 lines for artist
- **Dynamic font sizing:** Automatically reduces font size to fit content
  - Title: Starts at `cardWidth / 20 * 1.1`, min 10pt, can reduce to 40% of initial
  - Artist: Starts at `cardWidth / 20 * 0.9`, min 9pt, can reduce to 40% of initial
- **Auto-scrolling titles:** Long titles automatically scroll horizontally with animation
  - Scroll criteria: Long word (8+ chars) + multiple words, OR title length >= 20 chars
  - Smooth linear animation with pause at start/end
  - Scroll distance calculated as 90% of overflow width
- **Text width estimation:** Custom algorithm accounting for font family (Monument Extended vs Satoshi)
- **Smart ellipsis:** Only applied to last line when absolutely necessary
- **Text centering:** Horizontally centered within available width
- **Vertical centering:** Text block centered in available space below image
- **Color adaptation:** Always white text for contrast, no dynamic color calculation

**iOS Implementation:**
- **Single-line only:** `lineLimit(1)` hard limit on both title and artist
- **Fixed font sizes:** 12pt title (`.bold`), 10pt artist (`.medium`)
- **No wrapping:** Text truncates with "..." if too long
- **No scrolling:** Long text is just cut off
- **No dynamic sizing:** Font sizes never adjust
- **Basic positioning:** Simple VStack with fixed padding

**Impact:** **HIGH** - Long track/artist names are common in music. iOS users see truncated text that may be unreadable, while RN users see full text with scrolling or wrapping.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 673-702 (text width estimation), 934-983 (auto-scroll logic), 1113-1269 (text processing), 1418-1509 (title/artist rendering)
- iOS: `TuneTown/Views/CardView.swift` lines 69-80 (static single-line text)

**Implementation Notes:**
- SwiftUI `Text` supports multi-line with `.lineLimit(n)`
- Need custom font sizing logic similar to RN
- Auto-scrolling requires `ScrollView` with `.scrollDisabled(true)` and manual offset animation
- Text measurement: Use `Text.layoutPriority()` or `GeometryReader` with `preferenceKey`

---

### 4. ❌ Circular Artist Text Overlay

**React Native Implementation:**
- Uses `AdvancedCircularText` component in bottom-right corner
- Artist name displayed in circular path around a circle
- Dynamic sizing: Radius `cardWidth * 0.12` (15-30px range), Font `cardWidth * 0.04` (6-12pt range)
- Rotation animation: 18 seconds per full rotation, normal direction
- Tangent mode: Text follows tangent to circle
- Container: `cardWidth * 0.25` (30-60px) square, transparent background
- Position: Absolute, bottom 20px, right 20px

**iOS Implementation:**
- **Completely missing** - No circular text overlay at all

**Impact:** **MEDIUM** - Adds visual interest and showcases artist name prominently, but not critical for functionality.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 1811-1827 (circular text overlay)
- iOS: No equivalent

**Implementation Notes:**
- Would require custom SwiftUI `Path` drawing
- Could use `CAEmitterLayer` or Core Graphics for circular text
- Third-party library or custom implementation needed

---

### 5. ❌ Dominant Color Calculation

**React Native Implementation:**
- K-means clustering algorithm (5 clusters, 20 max iterations)
- Extracts dominant color from album art image
- Image scaling: Downscales to 50x50px before processing for performance
- Contrast adjustment: Ensures WCAG AA compliance (4.5:1 ratio) with white text
- HSL-based lightness adjustment if contrast insufficient
- Caching: Per-image URL cache to avoid recalculation
- Optional: Controlled via `enableDominantColor` prop
- Fallback: Uses `backgroundColor` prop if provided, or rarity-based defaults

**iOS Implementation:**
- Uses `albumArtPalettes.backgroundColor` directly from backend
- No color calculation, no dynamic extraction
- No contrast checking, no adjustment
- Static fallback: `#23243A` if palette missing

**Impact:** **LOW-MEDIUM** - Backend provides palette colors, so this is a "nice-to-have" optimization rather than critical feature. However, RN cards can look more vibrant when palette is missing.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 45-317 (K-means implementation), 854-931 (color calculation effect)
- iOS: `TuneTown/Views/CardView.swift` lines 26-29 (static palette usage)

**Implementation Notes:**
- Would require Core Image or vImage framework
- K-means implementation in Swift is straightforward
- Image processing performance considerations
- Can use `CIFilter` for color extraction

---

### 6. ❌ Rarity-Based Styling

**React Native Implementation:**
- Background colors based on rarity when palette missing:
  - Epic: `#000000` (pure black)
  - Gold: `#1A1508` (deep gold-tinted black)
  - Silver: `#0A0A0F` (cool silver-tinted black)
  - Bronze: `#1A0F08` (warm bronze-tinted black)
- Border animations vary by rarity (see #1)
- Rarity affects border type, speed, density

**iOS Implementation:**
- Uses palette colors only
- No rarity-based fallback colors
- `rarityTier` in model but not used for styling
- No visual distinction between rarities beyond palette colors

**Impact:** **MEDIUM** - Cards without palette data look identical regardless of rarity on iOS, while RN has distinct visual styling per rarity tier.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 834-852 (cardBackgroundColor logic), 568-580 (borderType calculation)
- iOS: `TuneTown/Views/CardView.swift` - No rarity usage

**Implementation Notes:**
- Simple conditional logic for rarity-based colors
- Can map `rarityTier` to color constants

---

### 7. ❌ Gradient Overlay Effects

**React Native Implementation:**
- Fade-out gradient from image to background
- `LinearGradient` from transparent to background color
- Creates smooth transition between image and text area
- Gradient positioned from image top to image bottom

**iOS Implementation:**
- **Hard cut** between image and background
- No gradient overlay, abrupt transition

**Impact:** **LOW-MEDIUM** - Aesthetic enhancement, improves visual flow but not critical.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 1323-1329 (gradient overlay)
- iOS: No equivalent

**Implementation Notes:**
- Easy in SwiftUI: `LinearGradient` overlay
- Use `.mask()` or `.overlay()` modifier

---

### 8. ❌ Interactive 3D Gestures

**React Native Implementation:**
- Pan gesture for 3D tilt effect
- Rotation on X and Y axes based on pan translation
- Spring animation back to center on release
- Perspective transform: 1000px perspective for 3D effect
- Saved rotation state for smooth interaction
- Sensitivity: 0.4 multiplier on translation
- Controlled via `interactive` prop

**iOS Implementation:**
- Only press scale effect (0.96 scale when pressed)
- No pan gestures, no 3D rotation, no tilt effects
- Basic button interaction only

**Impact:** **LOW** - Nice interactive touch, but not essential for functionality. More of a "delight" feature.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 1061-1083 (gesture handlers), 1086-1098 (animated style)
- iOS: `TuneTown/Views/CardView.swift` lines 12-21, 85 (press animation only)

**Implementation Notes:**
- SwiftUI `DragGesture` for pan detection
- Use `.rotation3DEffect()` modifier
- Combine with `@GestureState` for smooth interactions

---

### 9. ❌ Collection & Token Metadata Display

**React Native Implementation:**
- Displays `collectionName` if provided
- Displays `tokenId` formatted as "Token ID: #123" if provided
- Rendered below artist name with spacing
- Uses same dynamic font sizing as other text
- Same text color as artist name

**iOS Implementation:**
- **Not supported** - No props or rendering for collection/token info

**Impact:** **LOW** - Depends on whether this metadata is used in the app. May be important for NFT/crypto features.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 334-335 (props), 1580-1617 (rendering)
- iOS: No equivalent

**Implementation Notes:**
- Simple to add if needed
- Just additional text lines in VStack

---

### 10. ❌ Premium Text Shimmer Effect

**React Native Implementation:**
- Shimmer animation on title/artist text for premium craft numbers (#1, #2, #3)
- Animated gradient overlay moving across text
- Shimmer width: Text width + 60px
- Opacity: `rgba(255,255,255,0)` → `rgba(255,255,255,0.8)` → `rgba(255,255,255,0)`
- Continuous loop animation (1 second duration, infinite repeat)
- Text clipping to prevent overflow

**iOS Implementation:**
- **No shimmer effects** on any text

**Impact:** **LOW-MEDIUM** - Enhances premium feel, but text is still readable without it.

**Code References:**
- RN: `components/SkiaDropCard.tsx` lines 1656-1689 (shimmer effect), 708-727 (shimmer animation setup)
- iOS: No equivalent

**Implementation Notes:**
- Use `LinearGradient` with animated offset
- SwiftUI `TimelineView` or `Animation.repeatForever()`
- Mask gradient to text shape

---

## Prop/API Comparison

### React Native SkiaDropCard Props

```typescript
interface SkiaDropCardProps {
  imageUrl: string;                    // ✅ Supported
  title: string;                       // ✅ Supported (as trackName)
  artist: string;                      // ✅ Supported (as artistName)
  rarityTier: string;                  // ⚠️ In model, not used for styling
  craftNumber?: number | string;       // ❌ Not rendered
  onPress?: () => void;                // ✅ Supported
  style?: StyleProp<ViewStyle>;        // ⚠️ Limited support
  rotationX?: SharedValue<number>;     // ❌ Not supported
  rotationY?: SharedValue<number>;     // ❌ Not supported
  borderType?: 'gold' | 'silver' | 'bronze' | 'epic';  // ❌ Not supported
  borderWidth?: number;                // ⚠️ Fixed at 2
  interactive?: boolean;               // ❌ Always non-interactive (no gestures)
  collectionName?: string;             // ❌ Not supported
  tokenId?: string | number;           // ❌ Not supported
  staticBackgroundColor?: string;      // ⚠️ Uses palette or fallback
  backgroundColor?: string;            // ✅ Supported (from palette)
  enableDominantColor?: boolean;       // ❌ Not supported
  forceRedrawTrigger?: number;         // ❌ Not supported
  enableScrollAnimation?: boolean;     // ❌ Not supported
}
```

### iOS CardView Parameters

```swift
struct CardView: View {
    let card: UserCard                  // Model includes most props
    let cardWidth: CGFloat              // ✅ Supported
    let cardHeight: CGFloat             // ✅ Supported
    let onPress: () -> Void             // ✅ Supported
}
```

---

## Implementation Priority Recommendations

### Priority 1: Critical Features (Must Have)
1. **Craft Number Display** - Premium collectibles must be visible
2. **Multi-line Text Support** - Long titles/artists must be readable
3. **Dynamic Font Sizing** - Text must fit within card bounds

### Priority 2: High-Value Features (Should Have)
4. **Animated Shimmering Borders** - Core visual identity
5. **Auto-scrolling Titles** - Better UX for long text
6. **Premium Craft Badges** - Special styling for #1, #2, #3

### Priority 3: Visual Polish (Nice to Have)
7. **Gradient Overlay** - Smooth image-to-background transition
8. **Rarity-Based Fallback Colors** - Visual distinction when palette missing
9. **Circular Artist Text** - Unique branding element
10. **Premium Text Shimmer** - Enhanced premium feel

### Priority 4: Optional Enhancements
11. **3D Gesture Interactions** - Delight feature
12. **Dominant Color Calculation** - Optimization for missing palettes
13. **Collection/Token Metadata** - Only if used elsewhere

---

## Technical Implementation Notes

### For Animated Borders (Priority 2)
**Option A: Metal Shaders (Full Parity)**
- Requires Metal shader code (.metal file)
- Compile at runtime or build-time
- Full control over animation, matching RN exactly
- Higher complexity

**Option B: SwiftUI Canvas with Animations (Simpler)**
- Use `Canvas` with `TimelineView` for time-based animations
- Custom drawing with `Path` and gradients
- Easier to implement but may have performance trade-offs

**Option C: Core Animation Layers (Alternative)**
- `CAGradientLayer` with animated color stops
- `CAEmitterLayer` for shimmer particles
- Good performance, but less control

### For Text Handling (Priority 1)
- Use `Text` with `.lineLimit(nil)` for multi-line
- Implement custom font sizing with `@ViewBuilder`
- Use `GeometryReader` to measure text bounds
- Auto-scroll: `ScrollView` with `.scrollDisabled(true)` + manual offset animation

### For Craft Badges (Priority 1)
- `ZStack` for positioning
- `LinearGradient` for premium badge backgrounds
- `Circle()` or `RoundedRectangle` for badge shape
- `.overlay()` for glow effect
- `Animation.repeatForever()` for pulsing

---

## Testing Checklist

Once features are implemented, verify:

- [ ] Craft numbers #1, #2, #3 display with premium styling
- [ ] Long track names wrap or scroll appropriately
- [ ] Long artist names wrap appropriately
- [ ] Border animations are smooth (if implemented)
- [ ] Premium badges pulse/glow correctly
- [ ] Text is readable at all card sizes
- [ ] Cards match visual appearance of RN version
- [ ] Performance is acceptable with animations
- [ ] No text overflow or clipping issues
- [ ] Cards with missing palette data still look good

---

## Conclusion

The native iOS `CardView.swift` is a **minimal baseline implementation** that covers only the core card structure (image, title, artist) with basic styling. To achieve parity with the React Native `SkiaDropCard.tsx`, significant work is required across multiple areas:

- **Visual Effects:** Animated borders, premium badges, shimmer effects
- **Text Handling:** Multi-line support, dynamic sizing, auto-scrolling
- **Interactive Features:** 3D gestures, premium craft number display
- **Visual Polish:** Gradient overlays, circular text, rarity styling

**Estimated Effort:**
- Priority 1 features: ~2-3 days
- Priority 2 features: ~3-5 days
- Priority 3 features: ~2-3 days
- **Total: ~7-11 days** for full parity

**Recommendation:** Start with Priority 1 (Craft numbers, text handling) as these are functional gaps, then move to Priority 2 (borders, badges) for visual parity.

