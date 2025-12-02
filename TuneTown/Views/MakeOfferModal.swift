import SwiftUI

struct MakeOfferModal: View {
    @Binding var isPresented: Bool
    let listing: TradeListingBundle
    @Binding var offerSelectedInventory: [SelectedTradeCard]
    @Binding var offerCurrency: String
    @Binding var offerMessage: String
    @Binding var selectedListingItemIds: [Int]
    @Binding var userCurrencyBalance: Double
    @Binding var isSubmittingOffer: Bool
    let onOpenInventorySelector: () -> Void
    let onSubmitOffer: () async -> Void
    let onToggleListingItem: (Int) -> Void
    let maxTradeItems: Int
    
    private let selectedCardWidth = (UIScreen.main.bounds.width - 82) / 2 - 4
    private let selectedCardHeight: CGFloat
    
    init(
        isPresented: Binding<Bool>,
        listing: TradeListingBundle,
        offerSelectedInventory: Binding<[SelectedTradeCard]>,
        offerCurrency: Binding<String>,
        offerMessage: Binding<String>,
        selectedListingItemIds: Binding<[Int]>,
        userCurrencyBalance: Binding<Double>,
        isSubmittingOffer: Binding<Bool>,
        onOpenInventorySelector: @escaping () -> Void,
        onSubmitOffer: @escaping () async -> Void,
        onToggleListingItem: @escaping (Int) -> Void,
        maxTradeItems: Int
    ) {
        self._isPresented = isPresented
        self.listing = listing
        self._offerSelectedInventory = offerSelectedInventory
        self._offerCurrency = offerCurrency
        self._offerMessage = offerMessage
        self._selectedListingItemIds = selectedListingItemIds
        self._userCurrencyBalance = userCurrencyBalance
        self._isSubmittingOffer = isSubmittingOffer
        self.onOpenInventorySelector = onOpenInventorySelector
        self.onSubmitOffer = onSubmitOffer
        self.onToggleListingItem = onToggleListingItem
        self.maxTradeItems = maxTradeItems
        self.selectedCardHeight = selectedCardWidth * 1.5
    }
    
    private func validateCurrencyInput(_ newValue: String) -> String {
        // Strip non-numeric characters except decimal point
        let numericValue = newValue.filter { $0.isNumber || $0 == "." }
        
        // Validate the amount
        guard !numericValue.isEmpty else {
            return ""
        }
        
        if let amount = Double(numericValue) {
            if amount <= userCurrencyBalance {
                return numericValue
            } else {
                return String(format: "%.2f", userCurrencyBalance)
            }
        } else {
            return String(format: "%.2f", userCurrencyBalance)
        }
    }
    
    @ViewBuilder
    private var theyreTradingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
                            Text("They're Trading")
                                .font(.monumentExtended(size: 20))
                                .foregroundColor(.white)
                            
                            Text("Tap to select items you want (\(selectedListingItemIds.count) selected)")
                                .font(.system(size: 14))
                                .foregroundColor(.gray)
                            
                            LazyVGrid(columns: [
                                GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)
                            ], spacing: 8) {
                                ForEach(Array(listing.tradeListingItems.prefix(4))) { item in
                                    if let drop = item.drop {
                                        listingItemCardView(item: item, drop: drop)
                                    }
                                }
                            }
                            
                            if let wantsDescription = listing.wantsDescription, !wantsDescription.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Looking for:")
                                        .font(.monumentExtended(size: 11))
                                        .foregroundColor(.gray)
                                        .textCase(.uppercase)
                                        .tracking(1)
                                    
                                    Text(wantsDescription)
                                        .font(.system(size: 14))
                                        .foregroundColor(.white.opacity(0.8))
                                }
                                .padding(.top, 16)
                                .padding(.top, 16)
                                .overlay(
                                    Rectangle()
                                        .frame(height: 1)
                                        .foregroundColor(.white.opacity(0.1)),
                                    alignment: .top
                                )
                            }
                        }
                        .padding(20)
                        .background(Color.white.opacity(0.05))
                        .cornerRadius(20)
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
    }
    
    @ViewBuilder
    private var exchangeIcon: some View {
        HStack {
            Spacer()
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 24))
                .foregroundColor(.white)
            Spacer()
        }
        .padding(.vertical, 12)
    }
    
    @ViewBuilder
    private var yourOfferSection: some View {
        VStack(alignment: .leading, spacing: 12) {
                            Text("Your Offer")
                                .font(.monumentExtended(size: 20))
                                .foregroundColor(.white)
                            
                            Text("What you're offering in exchange")
                                .font(.system(size: 14))
                                .foregroundColor(.gray)
                            
                            LazyVGrid(columns: [
                                GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)
                            ], spacing: 8) {
                                ForEach(offerSelectedInventory) { item in
                                    offerSelectedCardView(item: item)
                                }
                                
                                if offerSelectedInventory.count < maxTradeItems {
                                    addCardPlaceholder
                                }
                            }
                            
                            // Currency Input
                            VStack(alignment: .leading, spacing: 8) {
                                Text("+ Coins (optional)")
                                    .font(.monumentExtended(size: 12))
                                    .foregroundColor(.gray)
                                    .textCase(.uppercase)
                                    .tracking(1)
                                
                                HStack(spacing: 12) {
                                    AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                    } placeholder: {
                                        Image(systemName: "dollarsign.circle.fill")
                                            .resizable()
                                            .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
                                    }
                                    .frame(width: 32, height: 32)
                                    
                                    TextField("0", text: $offerCurrency)
                                        .font(.monumentExtended(size: 16))
                                        .foregroundColor(.white)
                                        .keyboardType(.decimalPad)
                                        .onChange(of: offerCurrency) { newValue in
                                            offerCurrency = validateCurrencyInput(newValue)
                                        }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .background(Color.white.opacity(0.05))
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                )
                                
                                HStack(spacing: 6) {
                                    Text("Balance:")
                                        .font(.system(size: 13))
                                        .foregroundColor(.white)
                                    
                                    AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                    } placeholder: {
                                        Image(systemName: "dollarsign.circle.fill")
                                            .resizable()
                                            .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
                                    }
                                    .frame(width: 16, height: 16)
                                    
                                    Text(formatCurrency(userCurrencyBalance))
                                        .font(.system(size: 13))
                                        .foregroundColor(.white)
                                }
                                .padding(.top, 8)
                            }
                            .padding(.top, 16)
                            
                            // Message Input
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Message (optional)")
                                    .font(.monumentExtended(size: 12))
                                    .foregroundColor(.gray)
                                    .textCase(.uppercase)
                                    .tracking(1)
                                
                                TextEditor(text: $offerMessage)
                                    .font(.system(size: 15))
                                    .foregroundColor(.white)
                                    .frame(minHeight: 80, maxHeight: 120)
                                    .padding(16)
                                    .background(Color.white.opacity(0.05))
                                    .cornerRadius(12)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                    )
                            }
                            .padding(.top, 16)
                        }
                        .padding(20)
                        .background(Color.white.opacity(0.05))
                        .cornerRadius(20)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 40)
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 16) {
                        theyreTradingSection
                        exchangeIcon
                        yourOfferSection
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            isPresented = false
                        }
                    }) {
                        Image(systemName: "xmark")
                            .foregroundColor(.white)
                            .font(.system(size: 22))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .transaction { $0.animation = nil }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            Task {
                                await onSubmitOffer()
                            }
                        }
                    }) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22)
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            Color(red: 1.0, green: 0.43, blue: 0.78),
                                            Color(red: 127/255, green: 108/255, blue: 255/255),
                                            Color(red: 79/255, green: 70/255, blue: 229/255)
                                        ]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 100, height: 36)
                            
                            Text(isSubmittingOffer ? "Sending…" : "Send Offer")
                                .font(.monumentExtended(size: 12))
                                .foregroundColor(.white)
                        }
                    }
                    .buttonStyle(PlainButtonStyle())
                    .disabled(isSubmittingOffer || offerSelectedInventory.isEmpty)
                    .opacity((isSubmittingOffer || offerSelectedInventory.isEmpty) ? 0.3 : 1.0)
                    .animation(nil, value: isSubmittingOffer)
                    .animation(nil, value: offerSelectedInventory.isEmpty)
                    .transaction { $0.animation = nil }
                }
            }
        }
    }
    
    private func listingItemCardView(item: ListingItem, drop: DropDetails) -> some View {
        let isSelected = selectedListingItemIds.contains(item.id)
        let colors = getCardColorsFromPalettes(drop.albumArtPalettes)
        let bgColor = colors.backgroundColor ?? "#1A1B2E"
        let borderColor = colors.borderColor ?? "#7F6CFF"
        
        return Button(action: {
            onToggleListingItem(item.id)
        }) {
            ZStack {
                CardView(
                    card: UserCard(
                        id: drop.id,
                        imageUrl: drop.imageUrl ?? "",
                        trackName: drop.trackName ?? "Unknown Track",
                        artistName: drop.artistName ?? "Unknown Artist",
                        rarityTier: drop.rarityTier ?? "common",
                        craftNumber: drop.craftNumber ?? drop.id,
                        paletteAlbumSpotifyId: nil,
                        albumArtPalettes: drop.albumArtPalettes,
                        droppedAt: nil
                    ),
                    cardWidth: selectedCardWidth,
                    cardHeight: selectedCardHeight,
                    onPress: {}
                )
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(hex: bgColor) ?? Color(red: 26/255, green: 27/255, blue: 46/255))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(Color(hex: borderColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255), lineWidth: 2)
                        )
                )
                .opacity(isSelected ? 1.0 : 0.4)
                
                VStack {
                    HStack {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.green)
                                .padding(8)
                        } else {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.red)
                                .padding(8)
                        }
                        Spacer()
                    }
                    Spacer()
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private func offerSelectedCardView(item: SelectedTradeCard) -> some View {
        ZStack(alignment: .topLeading) {
            let colors = getCardColorsFromPalettes(item.albumArtPalettes)
            let bgColor = colors.backgroundColor ?? "#1A1B2E"
            let borderColor = colors.borderColor ?? "#7F6CFF"
            
            CardView(
                card: UserCard(
                    id: item.id,
                    imageUrl: item.imageUrl ?? "",
                    trackName: item.title,
                    artistName: item.artist,
                    rarityTier: item.rarity,
                    craftNumber: item.craftNumber,
                    paletteAlbumSpotifyId: nil,
                    albumArtPalettes: item.albumArtPalettes,
                    droppedAt: nil
                ),
                cardWidth: selectedCardWidth,
                cardHeight: selectedCardHeight,
                onPress: {}
            )
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(hex: bgColor) ?? Color(red: 26/255, green: 27/255, blue: 46/255))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(hex: borderColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255), lineWidth: 2)
                    )
            )
            
            // Remove button
            Button(action: {
                offerSelectedInventory.removeAll { $0.id == item.id && $0.type == item.type }
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .frame(width: 24, height: 24)
                    .background(Color.black.opacity(0.7))
                    .clipShape(Circle())
            }
            .padding(8)
        }
    }
    
    private var addCardPlaceholder: some View {
        Button(action: onOpenInventorySelector) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(style: StrokeStyle(lineWidth: 4, dash: [8]))
                    .foregroundColor(.white.opacity(0.3))
                    .frame(width: selectedCardWidth, height: selectedCardHeight)
                
                VStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.white)
                    Text("add song")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .textCase(.uppercase)
                        .tracking(1)
                }
            }
        }
    }
    
    // MARK: - Helper Functions
    private func formatCurrency(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
    }
}

#Preview {
    MakeOfferModal(
        isPresented: .constant(true),
        listing: TradeListingBundle(
            id: "1",
            listerUserId: "user1",
            wantsDescription: "Looking for rare tracks",
            createdAt: Date().ISO8601Format(),
            isActive: true,
            updatedAt: nil,
            profiles: ProfileStub(username: "testuser", avatarUrl: nil, fullName: "Test User"),
            tradeListingItems: []
        ),
        offerSelectedInventory: .constant([]),
        offerCurrency: .constant(""),
        offerMessage: .constant(""),
        selectedListingItemIds: .constant([]),
        userCurrencyBalance: .constant(1000),
        isSubmittingOffer: .constant(false),
        onOpenInventorySelector: {},
        onSubmitOffer: {},
        onToggleListingItem: { _ in },
        maxTradeItems: 4
    )
}

