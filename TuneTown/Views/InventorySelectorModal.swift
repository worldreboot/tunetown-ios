import SwiftUI

struct InventorySelectorModal: View {
    @Binding var isPresented: Bool
    @Binding var inventoryItems: [InventorySelectionItem]
    @Binding var dropCards: [SimpleDropDetails]
    @Binding var selectedInventory: [SelectedTradeCard]
    @Binding var inventorySearch: String
    @Binding var inventoryRarityFilter: String
    @Binding var inventoryLoading: Bool
    let mode: String
    let maxTradeItems: Int
    let onClose: () -> Void
    
    private let modalCardWidth = (UIScreen.main.bounds.width - 40 - 20) / 2
    private let modalCardHeight: CGFloat
    
    init(
        isPresented: Binding<Bool>,
        inventoryItems: Binding<[InventorySelectionItem]>,
        dropCards: Binding<[SimpleDropDetails]>,
        selectedInventory: Binding<[SelectedTradeCard]>,
        inventorySearch: Binding<String>,
        inventoryRarityFilter: Binding<String>,
        inventoryLoading: Binding<Bool>,
        mode: String,
        maxTradeItems: Int,
        onClose: @escaping () -> Void
    ) {
        self._isPresented = isPresented
        self._inventoryItems = inventoryItems
        self._dropCards = dropCards
        self._selectedInventory = selectedInventory
        self._inventorySearch = inventorySearch
        self._inventoryRarityFilter = inventoryRarityFilter
        self._inventoryLoading = inventoryLoading
        self.mode = mode
        self.maxTradeItems = maxTradeItems
        self.onClose = onClose
        self.modalCardHeight = modalCardWidth * 1.5
    }
    
    private var filteredItems: [(type: String, item: Any)] {
        let search = inventorySearch.lowercased().trimmingCharacters(in: .whitespaces)
        
        var result: [(type: String, item: Any)] = []
        
        // Filter inventory items
        let filteredInventory = inventoryItems.filter { item in
            let isSelected = selectedInventory.contains { $0.type == .inventory && $0.id == item.id }
            if isSelected { return true }
            
            let rarity = getInventoryMetadataValue(metadata: item.metadata, keys: ["rarity_tier", "rarity"], fallback: item.baseItem.category ?? "common").lowercased()
            if inventoryRarityFilter != "all" && rarity != inventoryRarityFilter.lowercased() {
                return false
            }
            
            if !search.isEmpty {
                let name = item.baseItem.name.lowercased()
                let artist = getInventoryMetadataValue(metadata: item.metadata, keys: ["artist_name", "artist"], fallback: "").lowercased()
                return name.contains(search) || artist.contains(search)
            }
            
            return true
        }
        
        result.append(contentsOf: filteredInventory.map { ("inventory", $0) })
        
        // Filter drop cards
        let filteredDrops = dropCards.filter { card in
            let isSelected = selectedInventory.contains { $0.type == .drop && $0.id == card.id }
            if isSelected { return true }
            
            let rarity = (card.rarityTier ?? "common").lowercased()
            if inventoryRarityFilter != "all" && rarity != inventoryRarityFilter.lowercased() {
                return false
            }
            
            if !search.isEmpty {
                let trackName = (card.trackName ?? "").lowercased()
                let artistName = (card.artistName ?? "").lowercased()
                return trackName.contains(search) || artistName.contains(search)
            }
            
            return true
        }
        
        result.append(contentsOf: filteredDrops.map { ("drop", $0) })
        
        return result
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Search Bar
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                            .font(.system(size: 16))
                        
                        TextField("search cards", text: $inventorySearch)
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(16)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    
                    // Inventory Grid
                    if inventoryLoading {
                        Spacer()
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        Spacer()
                    } else if filteredItems.isEmpty {
                        Spacer()
                        VStack(spacing: 8) {
                            Text("no cards found")
                                .font(.monumentExtended(size: 16))
                                .foregroundColor(.white)
                            Text("try adjusting your search or filters")
                                .font(.system(size: 13))
                                .foregroundColor(.gray)
                        }
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVGrid(columns: [
                                GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)
                            ], spacing: 16) {
                                // Inventory items
                                ForEach(inventoryItems.filter { item in
                                    let search = inventorySearch.lowercased().trimmingCharacters(in: .whitespaces)
                                    let isSelected = selectedInventory.contains { $0.type == .inventory && $0.id == item.id }
                                    if isSelected { return true }
                                    
                                    let rarity = getInventoryMetadataValue(metadata: item.metadata, keys: ["rarity_tier", "rarity"], fallback: item.baseItem.category ?? "common").lowercased()
                                    if inventoryRarityFilter != "all" && rarity != inventoryRarityFilter.lowercased() {
                                        return false
                                    }
                                    
                                    if !search.isEmpty {
                                        let name = item.baseItem.name.lowercased()
                                        let artist = getInventoryMetadataValue(metadata: item.metadata, keys: ["artist_name", "artist"], fallback: "").lowercased()
                                        return name.contains(search) || artist.contains(search)
                                    }
                                    
                                    return true
                                }, id: \.id) { item in
                                    inventoryCardView(item: item)
                                }
                                
                                // Drop cards
                                ForEach(dropCards.filter { card in
                                    let search = inventorySearch.lowercased().trimmingCharacters(in: .whitespaces)
                                    let isSelected = selectedInventory.contains { $0.type == .drop && $0.id == card.id }
                                    if isSelected { return true }
                                    
                                    let rarity = (card.rarityTier ?? "common").lowercased()
                                    if inventoryRarityFilter != "all" && rarity != inventoryRarityFilter.lowercased() {
                                        return false
                                    }
                                    
                                    if !search.isEmpty {
                                        let trackName = (card.trackName ?? "").lowercased()
                                        let artistName = (card.artistName ?? "").lowercased()
                                        return trackName.contains(search) || artistName.contains(search)
                                    }
                                    
                                    return true
                                }, id: \.id) { card in
                                    dropCardView(card: card)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 16)
                            .padding(.bottom, 100)
                        }
                    }
                    
                    // Bottom Actions
                    HStack {
                        Text("\(selectedInventory.count)/\(maxTradeItems) selected")
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                        
                        Spacer()
                        
                        Button(action: onClose) {
                            Text("done")
                                .font(.monumentExtended(size: 13))
                                .foregroundColor(.black)
                                .padding(.horizontal, 24)
                                .padding(.vertical, 12)
                                .background(Color.white)
                                .cornerRadius(22)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .background(Color.black)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Text("add cards")
                        .font(.monumentExtended(size: 18))
                        .foregroundColor(.white)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            onClose()
                        }
                    }) {
                        Image(systemName: "xmark")
                            .foregroundColor(.white)
                            .font(.system(size: 20))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .transaction { $0.animation = nil }
                }
            }
        }
    }
    
    private func inventoryCardView(item: InventorySelectionItem) -> some View {
        let isSelected = selectedInventory.contains { $0.type == .inventory && $0.id == item.id }
        let rarity = getInventoryMetadataValue(metadata: item.metadata, keys: ["rarity_tier", "rarity"], fallback: item.baseItem.category ?? "common")
        
        return Button(action: {
            if isSelected {
                selectedInventory.removeAll { $0.type == .inventory && $0.id == item.id }
            } else {
                if selectedInventory.count < maxTradeItems {
                    selectedInventory.append(SelectedTradeCard(inventoryItem: item))
                }
            }
        }) {
            ZStack {
                CardView(
                    card: UserCard(
                        id: item.id,
                        imageUrl: item.baseItem.imageUrl ?? "",
                        trackName: item.baseItem.name,
                        artistName: getInventoryMetadataValue(metadata: item.metadata, keys: ["artist_name", "artist"], fallback: "Inventory Item"),
                        rarityTier: rarity,
                        craftNumber: nil,
                        paletteAlbumSpotifyId: nil,
                        albumArtPalettes: nil,
                        droppedAt: nil
                    ),
                    cardWidth: modalCardWidth,
                    cardHeight: modalCardHeight,
                    onPress: {},
                    isInteractive: false
                )
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color(hex: "#1A1B2E") ?? Color(red: 26/255, green: 27/255, blue: 46/255))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(isSelected ? Color(red: 127/255, green: 108/255, blue: 255/255) : Color.clear, lineWidth: 2)
                        )
                        .shadow(color: isSelected ? Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.35) : .clear, radius: 10, x: 0, y: 6)
                )
                
                if isSelected {
                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: "checkmark")
                                .font(.system(size: 16))
                                .foregroundColor(.black)
                                .frame(width: 28, height: 28)
                                .background(Color.white)
                                .clipShape(Circle())
                                .padding(12)
                        }
                        Spacer()
                    }
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private func dropCardView(card: SimpleDropDetails) -> some View {
        let isSelected = selectedInventory.contains { $0.type == .drop && $0.id == card.id }
        let colors = getCardColorsFromPalettes(card.albumArtPalettes)
        let bgColor = colors.backgroundColor ?? "#1A1B2E"
        let borderColor = colors.borderColor ?? "#7F6CFF"
        
        return Button(action: {
            print("🎯 [InventorySelectorModal] Tapped drop card \(card.id), currently selected: \(isSelected)")
            if isSelected {
                selectedInventory.removeAll { $0.type == .drop && $0.id == card.id }
                print("🎯 [InventorySelectorModal] Removed drop \(card.id), new count: \(selectedInventory.count)")
            } else {
                if selectedInventory.count < maxTradeItems {
                    let newCard = SelectedTradeCard(dropItem: card)
                    selectedInventory.append(newCard)
                    print("🎯 [InventorySelectorModal] Added drop \(card.id), new count: \(selectedInventory.count)")
                } else {
                    print("🎯 [InventorySelectorModal] Cannot add drop \(card.id), max items reached: \(maxTradeItems)")
                }
            }
        }) {
            ZStack {
                CardView(
                    card: UserCard(
                        id: card.id,
                        imageUrl: card.imageUrl ?? "",
                        trackName: card.trackName ?? "Unknown Track",
                        artistName: card.artistName ?? "Unknown Artist",
                        rarityTier: card.rarityTier ?? "common",
                        craftNumber: card.craftNumber ?? card.id,
                        paletteAlbumSpotifyId: nil,
                        albumArtPalettes: card.albumArtPalettes,
                        droppedAt: nil
                    ),
                    cardWidth: modalCardWidth,
                    cardHeight: modalCardHeight,
                    onPress: {},
                    isInteractive: false
                )
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(Color(hex: bgColor) ?? Color(red: 26/255, green: 27/255, blue: 46/255))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(isSelected ? Color(red: 127/255, green: 108/255, blue: 255/255) : Color(hex: borderColor) ?? Color(red: 127/255, green: 108/255, blue: 255/255), lineWidth: 2)
                        )
                        .shadow(color: isSelected ? Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.35) : .clear, radius: 10, x: 0, y: 6)
                )
                
                if isSelected {
                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: "checkmark")
                                .font(.system(size: 16))
                                .foregroundColor(.black)
                                .frame(width: 28, height: 28)
                                .background(Color.white)
                                .clipShape(Circle())
                                .padding(12)
                        }
                        Spacer()
                    }
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    InventorySelectorModal(
        isPresented: .constant(true),
        inventoryItems: .constant([]),
        dropCards: .constant([]),
        selectedInventory: .constant([]),
        inventorySearch: .constant(""),
        inventoryRarityFilter: .constant("all"),
        inventoryLoading: .constant(false),
        mode: "create",
        maxTradeItems: 4,
        onClose: {}
    )
}

