import SwiftUI
import Supabase

struct InboxView: View {
    @State private var incomingOffers: [TradeOffer] = []
    @State private var outgoingOffers: [TradeOffer] = []
    @State private var isLoading = true
    @State private var isRefreshing = false
    @State private var viewMode: ViewMode = .incoming
    @State private var isConfirmModalVisible = false
    @State private var offerToConfirm: TradeOffer? = nil
    @State private var isAccepting = false
    
    // Alert state
    @State private var alertTitle: String = "Error"
    @State private var alertMessage: String?
    @State private var showAlert = false
    @State private var showSuccessAlert = false
    @State private var successMessage: String?
    
    // Confirmation dialog state
    @State private var showDeclineConfirmation = false
    @State private var offerToDecline: String?
    @State private var showCancelConfirmation = false
    @State private var offerToCancel: String?
    @State private var isPro: Bool = false
    
    enum ViewMode {
        case incoming
        case outgoing
    }
    
    var combinedOffers: [TradeOffer] {
        viewMode == .incoming ? incomingOffers : outgoingOffers
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if isLoading {
                VStack(spacing: 16) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                    Text("Loading offers...")
                        .font(.system(size: 14))
                        .foregroundColor(Color(red: 136/255, green: 136/255, blue: 136/255))
                }
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        // Title
                        Text("inbox")
                            .font(.monumentExtended(size: 32))
                            .foregroundColor(.white)
                            .tracking(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.top, 20)
                            .padding(.bottom, 24)
                        
                        // Switcher for incoming/outgoing offers
                        HStack(spacing: 4) {
                            // Incoming Button
                            Button(action: {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    viewMode = .incoming
                                }
                            }) {
                                HStack(spacing: 8) {
                                    Text("Incoming")
                                        .font(.system(size: 16, weight: viewMode == .incoming ? .semibold : .medium))
                                        .foregroundColor(.white)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .layoutPriority(1)
                                    
                                    if incomingOffers.count > 0 {
                                        Text("\(incomingOffers.count)")
                                            .font(.monumentExtended(size: 12))
                                            .fontWeight(.bold)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                                            .cornerRadius(10)
                                            .frame(minWidth: 20, minHeight: 20)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 16)
                                .background(
                                    viewMode == .incoming
                                        ? Color.black
                                        : Color.clear
                                )
                                .cornerRadius(21)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 21)
                                        .stroke(
                                            viewMode == .incoming
                                                ? Color.white.opacity(0.2)
                                                : Color.clear,
                                            lineWidth: 1
                                        )
                                )
                            }
                            
                            // Outgoing Button
                            Button(action: {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    viewMode = .outgoing
                                }
                            }) {
                                HStack(spacing: 8) {
                                    Text("Outgoing")
                                        .font(.system(size: 16, weight: viewMode == .outgoing ? .semibold : .medium))
                                        .foregroundColor(.white)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .layoutPriority(1)
                                    
                                    if outgoingOffers.count > 0 {
                                        Text("\(outgoingOffers.count)")
                                            .font(.monumentExtended(size: 12))
                                            .fontWeight(.bold)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                                            .cornerRadius(10)
                                            .frame(minWidth: 20, minHeight: 20)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 16)
                                .background(
                                    viewMode == .outgoing
                                        ? Color.black
                                        : Color.clear
                                )
                                .cornerRadius(21)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 21)
                                        .stroke(
                                            viewMode == .outgoing
                                                ? Color.white.opacity(0.2)
                                                : Color.clear,
                                            lineWidth: 1
                                        )
                                )
                            }
                        }
                        .padding(4)
                        .background(Color.white.opacity(0.05))
                        .cornerRadius(25)
                        .frame(width: 240)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                        
                        // Offers List or Empty State
                        if combinedOffers.isEmpty {
                            VStack(spacing: 16) {
                                Image(systemName: "envelope")
                                    .font(.system(size: 48))
                                    .foregroundColor(Color(red: 68/255, green: 68/255, blue: 68/255))
                                    .padding(.top, 80)
                                
                                Text("No offers yet")
                                    .font(.monumentExtended(size: 18))
                                    .foregroundColor(Color(red: 102/255, green: 102/255, blue: 102/255))
                                    .tracking(1)
                                
                                Text("Trade offers will appear here")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(red: 68/255, green: 68/255, blue: 68/255))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                        } else {
                            LazyVStack(spacing: 16) {
                                ForEach(combinedOffers) { offer in
                                    OfferCardView(
                                        offer: offer,
                                        viewMode: viewMode,
                                        onAccept: {
                                            handleAcceptOffer(offer: offer)
                                        },
                                        onDecline: {
                                            offerToDecline = offer.id
                                            showDeclineConfirmation = true
                                        },
                                        onCancel: {
                                            offerToCancel = offer.id
                                            showCancelConfirmation = true
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        
                        // Bottom padding for tab bar
                        Spacer()
                            .frame(height: 100)
                    }
                }
                .refreshable {
                    await refreshOffers()
                }
            }
        }
        .sheet(item: $offerToConfirm) { offer in
            ConfirmTradeModal(
                offer: offer,
                isPresented: Binding(
                    get: { offerToConfirm != nil },
                    set: { 
                        if !$0 { 
                            offerToConfirm = nil
                            isConfirmModalVisible = false
                        }
                    }
                ),
                isAccepting: $isAccepting,
                onConfirm: {
                    handleConfirmAccept()
                },
                onCancel: {
                    offerToConfirm = nil
                    isConfirmModalVisible = false
                }
            )
        }
        .onAppear {
            Task {
                await checkProStatus()
                await fetchTradeOffers()
                refreshBadgeCount()
            }
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            if let message = alertMessage {
                Text(message)
            }
        }
        .alert("Success", isPresented: $showSuccessAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            if let message = successMessage {
                Text(message)
            }
        }
        .confirmationDialog("Decline Offer", isPresented: $showDeclineConfirmation, titleVisibility: .visible) {
            Button("Decline", role: .destructive) {
                if let offerId = offerToDecline {
                    handleDeclineOffer(offerId: offerId)
                }
                offerToDecline = nil
            }
            Button("Cancel", role: .cancel) {
                offerToDecline = nil
            }
        } message: {
            Text("Are you sure you want to decline this trade offer?")
        }
        .confirmationDialog("Cancel Offer", isPresented: $showCancelConfirmation, titleVisibility: .visible) {
            Button("Cancel Offer", role: .destructive) {
                if let offerId = offerToCancel {
                    handleCancelOffer(offerId: offerId)
                }
                offerToCancel = nil
            }
            Button("Keep Offer", role: .cancel) {
                offerToCancel = nil
            }
        } message: {
            Text("Are you sure you want to cancel this trade offer?")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("RefreshInboxBadge"))) { _ in
            // Badge will be refreshed when InboxView appears or when offers are fetched
        }
    }
    
    private func checkProStatus() async {
        do {
            let hasPro = try await EntitlementService.shared.hasProAccess()
            await MainActor.run {
                self.isPro = hasPro
            }
        } catch {
            print("Error checking pro status: \(error)")
            await MainActor.run {
                self.isPro = false
            }
        }
    }
    
    private func fetchTradeOffers() async {
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else {
                await MainActor.run {
                    isLoading = false
                }
                return
            }
            
            // Fetch incoming offers (where user is receiver)
            // Note: Using simplified query structure - may need adjustment based on actual Supabase Swift client API
            let incomingResponse: [TradeOfferResponse] = try await SupabaseManager.client
                .from("trade_offers")
                .select("""
                    id,
                    proposer_user_id,
                    receiver_user_id,
                    proposer_currency_offered,
                    status,
                    created_at,
                    profiles!trade_offers_proposer_user_id_fkey (
                        username,
                        avatar_url,
                        full_name
                    ),
                    trade_offer_drop_items (
                        id,
                        item_role,
                        user_drop_id,
                        user_drops (
                            id,
                            user_id,
                            track_name,
                            artist_name,
                            image_url,
                            rarity_tier,
                            craft_number,
                            background_color,
                            border_color,
                            album_art_palettes!user_drops_palette_album_spotify_id_fkey (
                                background_color,
                                border_color
                            )
                        )
                    ),
                    trade_interactions (
                        id,
                        message_text,
                        action_type
                    )
                """)
                .eq("receiver_user_id", value: user.id)
                .eq("status", value: "pending")
                .order("created_at", ascending: false)
                .limit(50)
                .execute()
                .value
            
            // Fetch outgoing offers (where user is proposer)
            let outgoingResponse: [TradeOfferResponse] = try await SupabaseManager.client
                .from("trade_offers")
                .select("""
                    id,
                    proposer_user_id,
                    receiver_user_id,
                    proposer_currency_offered,
                    status,
                    created_at,
                    profiles!trade_offers_receiver_user_id_fkey (
                        username,
                        avatar_url,
                        full_name
                    ),
                    trade_offer_drop_items (
                        id,
                        item_role,
                        user_drop_id,
                        user_drops (
                            id,
                            user_id,
                            track_name,
                            artist_name,
                            image_url,
                            rarity_tier,
                            craft_number,
                            background_color,
                            border_color,
                            album_art_palettes!user_drops_palette_album_spotify_id_fkey (
                                background_color,
                                border_color
                            )
                        )
                    ),
                    trade_interactions (
                        id,
                        message_text,
                        action_type
                    )
                """)
                .eq("proposer_user_id", value: user.id)
                .eq("status", value: "pending")
                .order("created_at", ascending: false)
                .limit(50)
                .execute()
                .value
            
            // Transform responses to TradeOffer models
            let transformedIncoming = transformOffers(incomingResponse, isIncoming: true)
            let transformedOutgoing = transformOffers(outgoingResponse, isIncoming: false)
            
            await MainActor.run {
                self.incomingOffers = transformedIncoming
                self.outgoingOffers = transformedOutgoing
                self.isLoading = false
            }
        } catch {
            print("Error fetching trade offers: \(error)")
            await MainActor.run {
                self.isLoading = false
            }
        }
    }
    
    private func transformOffers(_ responses: [TradeOfferResponse], isIncoming: Bool) -> [TradeOffer] {
        return responses.compactMap { response in
            // Skip invalid offers (they should already be filtered by status, but double-check)
            if response.status == "invalid" {
                return nil
            }
            
            // Transform items
            let offeredItems = (response.tradeOfferDropItems ?? [])
                .filter { $0.itemRole == "proposer" && $0.userDrops != nil }
                .map { item -> TradeOfferItem in
                    TradeOfferItem(
                        id: item.id,
                        userDropId: item.userDropId,
                        drop: item.userDrops
                    )
                }
            
            let requestedItems = (response.tradeOfferDropItems ?? [])
                .filter { $0.itemRole == "receiver" && $0.userDrops != nil }
                .map { item -> TradeOfferItem in
                    TradeOfferItem(
                        id: item.id,
                        userDropId: item.userDropId,
                        drop: item.userDrops
                    )
                }
            
            let messageInteraction = (response.tradeInteractions ?? [])
                .first { $0.actionType == "message" }
            
            return TradeOffer(
                id: response.id,
                fromUserId: response.proposerUserId,
                toUserId: response.receiverUserId,
                wantsDescription: messageInteraction?.messageText,
                createdAt: response.createdAt,
                profiles: response.profiles ?? ProfileStub(username: nil, avatarUrl: nil, fullName: nil),
                offeredItems: offeredItems,
                requestedItems: requestedItems,
                currencyOffered: response.proposerCurrencyOffered
            )
        }
    }
    
    private func refreshOffers() async {
        isRefreshing = true
        await fetchTradeOffers()
        isRefreshing = false
    }
    
    private func handleAcceptOffer(offer: TradeOffer) {
        guard isPro else {
            // Trigger Superwall paywall for free users
            SuperwallManager.shared.forcePresentPaywall(placement: "trade_trigger") {
                // After paywall is dismissed, refresh pro status in case user upgraded
                Task {
                    await checkProStatus()
                    // If user upgraded, proceed with accepting the offer
                    await MainActor.run {
                        if self.isPro {
                            // Use the offer that was passed in - the sheet(item:) modifier will automatically show
                            self.offerToConfirm = offer
                        }
                    }
                }
            }
            return
        }
        
        print("✅ [InboxView] Showing confirm modal for offer: \(offer.id)")
        print("   - Offered items count: \(offer.offeredItems.count)")
        print("   - Requested items count: \(offer.requestedItems.count)")
        
        // Set the offer - the sheet(item:) modifier will automatically show when offerToConfirm is set
        offerToConfirm = offer
    }
    
    private func handleConfirmAccept() {
        guard let offer = offerToConfirm else { return }
        
        Task {
            await MainActor.run {
                isAccepting = true
            }
            
            do {
                let result: Bool = try await SupabaseManager.client
                    .rpc("accept_trade_offer", params: ["offer_id_in": AnyCodable(offer.id)])
                    .execute()
                    .value
                
                await MainActor.run {
                    incomingOffers.removeAll { $0.id == offer.id }
                    isConfirmModalVisible = false
                    offerToConfirm = nil
                    isAccepting = false
                    showSuccess(message: "Trade offer accepted! Items have been exchanged.")
                }
                
                // Refresh offers and badge
                await fetchTradeOffers()
                refreshBadgeCount()
            } catch {
                print("Error accepting offer: \(error)")
                await MainActor.run {
                    isAccepting = false
                    let errorString = String(describing: error)
                    if errorString.contains("PRO_REQUIRED") {
                        // Trigger Superwall paywall for pro-required errors
                        SuperwallManager.shared.forcePresentPaywall(placement: "trade_trigger") {
                            Task {
                                await checkProStatus()
                            }
                        }
                    } else {
                        let errorMessage = parseAcceptErrorMessage(from: error)
                        showErrorAlert(title: "Error", message: errorMessage)
                    }
                }
            }
        }
    }
    
    private func handleDeclineOffer(offerId: String) {
        Task {
            do {
                let result: Bool = try await SupabaseManager.client
                    .rpc("decline_trade_offer", params: ["offer_id_in": AnyCodable(offerId)])
                    .execute()
                    .value
                
                await MainActor.run {
                    incomingOffers.removeAll { $0.id == offerId }
                    showSuccess(message: "Trade offer declined")
                }
                
                // Refresh offers and badge
                await fetchTradeOffers()
                refreshBadgeCount()
            } catch {
                print("Error declining offer: \(error)")
                await MainActor.run {
                    showErrorAlert(title: "Error", message: "Failed to decline offer. Please try again.")
                }
            }
        }
    }
    
    static func formatNumber(_ number: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: number)) ?? String(format: "%.2f", number)
    }
    
    private func handleCancelOffer(offerId: String) {
        Task {
            do {
                let result: Bool = try await SupabaseManager.client
                    .rpc("cancel_trade_offer", params: ["offer_id_in": AnyCodable(offerId)])
                    .execute()
                    .value
                
                await MainActor.run {
                    incomingOffers.removeAll { $0.id == offerId }
                    outgoingOffers.removeAll { $0.id == offerId }
                    showSuccess(message: "Trade offer cancelled")
                }
                
                // Refresh offers
                await fetchTradeOffers()
            } catch {
                print("Error cancelling offer: \(error)")
                await MainActor.run {
                    showErrorAlert(title: "Error", message: "Failed to cancel offer. Please try again.")
                }
            }
        }
    }
    
    // MARK: - Helper Functions
    private func showErrorAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showAlert = true
    }
    
    private func showSuccess(message: String) {
        successMessage = message
        showSuccessAlert = true
    }
    
    private func parseAcceptErrorMessage(from error: Error) -> String {
        let errorString = String(describing: error)
        if errorString.contains("PRO_REQUIRED") {
            return "Trading is a Pro feature. Please upgrade to Pro to accept trade offers."
        } else if errorString.contains("INSUFFICIENT_FUNDS") {
            return "Insufficient funds to complete this trade."
        } else if errorString.contains("INTEGRITY_ERROR") {
            return "Some items are no longer available."
        } else {
            return error.localizedDescription.isEmpty ? "Failed to accept offer. Please try again." : error.localizedDescription
        }
    }
    
    private func refreshBadgeCount() {
        // Post notification to refresh badge count in CustomTabBar
        NotificationCenter.default.post(name: NSNotification.Name("RefreshInboxBadge"), object: nil)
    }
}

// MARK: - Offer Card View
struct OfferCardView: View {
    let offer: TradeOffer
    let viewMode: InboxView.ViewMode
    let onAccept: () -> Void
    let onDecline: () -> Void
    let onCancel: () -> Void
    
    private let cardWidth: CGFloat = (UIScreen.main.bounds.width - 88) / 2
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // User Header
            HStack(spacing: 12) {
                AsyncImage(url: URL(string: offer.profiles.avatarUrl ?? "https://via.placeholder.com/40")) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .frame(width: 40, height: 40)
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        Image(systemName: "person.fill")
                            .foregroundColor(.white.opacity(0.5))
                    @unknown default:
                        EmptyView()
                    }
                }
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.profiles.username ?? offer.profiles.fullName ?? "unknown")
                        .font(.monumentExtended(size: 16))
                        .foregroundColor(.white)
                    
                    Text(getTimeAgo(offer.createdAt))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color(red: 204/255, green: 204/255, blue: 204/255))
                }
                
                Spacer()
            }
            .padding(.bottom, 4)
            
            // Trade Description
            if let description = offer.wantsDescription, !description.isEmpty {
                Text(description)
                    .font(.system(size: 15))
                    .foregroundColor(.white)
                    .lineSpacing(4)
                    .padding(.bottom, 4)
            }
            
            // They're Offering Section
            VStack(alignment: .leading, spacing: 12) {
                Text("they're offering")
                    .font(.monumentExtended(size: 12))
                    .foregroundColor(Color(red: 136/255, green: 136/255, blue: 136/255))
                    .textCase(.uppercase)
                    .tracking(1)
                
                // Cards Grid
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8)
                ], spacing: 8) {
                    ForEach(offer.offeredItems.prefix(4)) { item in
                        if let drop = item.drop {
                            CardView(
                                card: dropToUserCard(drop),
                                cardWidth: cardWidth,
                                cardHeight: cardWidth * 1.5,
                                onPress: {},
                                enableScrollAnimation: true,
                                staticBackgroundColor: getDropBackgroundColor(drop)
                            )
                        }
                    }
                }
                
                // Currency Offered
                if let currency = offer.currencyOffered, currency > 0 {
                    HStack(spacing: 6) {
                        AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } placeholder: {
                            Image(systemName: "dollarsign.circle.fill")
                                .resizable()
                                .foregroundColor(Color(red: 76/255, green: 175/255, blue: 80/255))
                        }
                        .frame(width: 22, height: 22)
                        
                        Text("+\(InboxView.formatNumber(currency))")
                            .font(.monumentExtended(size: 14))
                            .foregroundColor(Color(red: 76/255, green: 175/255, blue: 80/255))
                            .tracking(0.5)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(red: 76/255, green: 175/255, blue: 80/255).opacity(0.15))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(red: 76/255, green: 175/255, blue: 80/255).opacity(0.3), lineWidth: 1)
                    )
                    .frame(maxWidth: .infinity)
                }
            }
            
            // Trade Exchange Icon
            if !offer.requestedItems.isEmpty {
                HStack {
                    Spacer()
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 24))
                        .foregroundColor(.white)
                    Spacer()
                }
                .padding(.vertical, 8)
            }
            
            // For Your Section
            if !offer.requestedItems.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("for your")
                        .font(.monumentExtended(size: 12))
                        .foregroundColor(Color(red: 136/255, green: 136/255, blue: 136/255))
                        .textCase(.uppercase)
                        .tracking(1)
                    
                    // Cards Grid
                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)
                    ], spacing: 8) {
                        ForEach(offer.requestedItems.prefix(4)) { item in
                            if let drop = item.drop {
                                CardView(
                                    card: dropToUserCard(drop),
                                    cardWidth: cardWidth,
                                    cardHeight: cardWidth * 1.5,
                                    onPress: {},
                                    enableScrollAnimation: true,
                                    staticBackgroundColor: getDropBackgroundColor(drop)
                                )
                            }
                        }
                    }
                }
            }
            
            // Action Buttons
            HStack(spacing: 12) {
                if viewMode == .incoming {
                    // Decline Button
                    Button(action: onDecline) {
                        Text("Decline")
                            .font(.monumentExtended(size: 14))
                            .foregroundColor(Color(red: 255/255, green: 68/255, blue: 68/255))
                            .tracking(0.5)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color(red: 255/255, green: 68/255, blue: 68/255).opacity(0.1))
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color(red: 255/255, green: 68/255, blue: 68/255), lineWidth: 1.5)
                            )
                    }
                    
                    // Accept Button
                    Button(action: onAccept) {
                        Text("Accept")
                            .font(.monumentExtended(size: 14))
                            .foregroundColor(.white)
                            .tracking(0.5)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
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
                            .cornerRadius(12)
                    }
                } else {
                    // Cancel Button
                    Button(action: onCancel) {
                        Text("Cancel")
                            .font(.monumentExtended(size: 14))
                            .foregroundColor(Color(red: 255/255, green: 165/255, blue: 0/255))
                            .tracking(0.5)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color(red: 255/255, green: 165/255, blue: 0/255).opacity(0.1))
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color(red: 255/255, green: 165/255, blue: 0/255), lineWidth: 1.5)
                            )
                    }
                }
            }
            .padding(.top, 8)
        }
        .padding(16)
        .background(Color.white.opacity(0.05))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Helper to convert DropDetails to UserCard
private func dropToUserCard(_ drop: DropDetails) -> UserCard {
    // The DropDetails model should already have populated albumArtPalettes from direct columns
    // (background_color and border_color) per its init logic, but we ensure it exists
    let palettes = drop.albumArtPalettes
    
    return UserCard(
        id: drop.id,
        imageUrl: drop.imageUrl ?? "",
        trackName: drop.trackName ?? "Unknown Track",
        artistName: drop.artistName ?? "Unknown Artist",
        rarityTier: drop.rarityTier ?? "common",
        craftNumber: drop.craftNumber ?? drop.id,
        paletteAlbumSpotifyId: nil,
        albumArtPalettes: palettes,
        droppedAt: nil
    )
}

// MARK: - Helper to get background color from drop
private func getDropBackgroundColor(_ drop: DropDetails) -> String? {
    // DropDetails prioritizes direct columns, so albumArtPalettes should have the color
    return drop.albumArtPalettes?.backgroundColor
}

// MARK: - Helper to get border color from drop  
private func getDropBorderColor(_ drop: DropDetails) -> String? {
    // DropDetails prioritizes direct columns, so albumArtPalettes should have the color
    return drop.albumArtPalettes?.borderColor
}

// MARK: - Confirm Trade Modal
struct ConfirmTradeModal: View {
    let offer: TradeOffer
    @Binding var isPresented: Bool
    @Binding var isAccepting: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void
    
    private let cardWidth: CGFloat = (UIScreen.main.bounds.width - 96) / 2
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.95)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header
                HStack {
                    Text("Confirm Trade")
                        .font(.monumentExtended(size: 22))
                        .foregroundColor(.white)
                        .tracking(1)
                    
                    Spacer()
                    
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.system(size: 24))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                }
                .padding(20)
                .padding(.bottom, 16)
                .overlay(
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color.white.opacity(0.1)),
                    alignment: .bottom
                )
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // You Will Receive Section
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(spacing: 10) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(Color(red: 76/255, green: 175/255, blue: 80/255))
                                
                                Text("You Will Receive")
                                    .font(.monumentExtended(size: 16))
                                    .foregroundColor(.white)
                                    .tracking(0.5)
                            }
                            
                            if offer.offeredItems.isEmpty {
                                Text("No items to receive")
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                                    .padding(.vertical, 20)
                            } else {
                                LazyVGrid(columns: [
                                    GridItem(.flexible(), spacing: 12),
                                    GridItem(.flexible(), spacing: 12)
                                ], spacing: 16) {
                                    ForEach(offer.offeredItems) { item in
                                        if let drop = item.drop {
                                            CardView(
                                                card: dropToUserCard(drop),
                                                cardWidth: cardWidth,
                                                cardHeight: cardWidth * 1.5,
                                                onPress: {},
                                                enableScrollAnimation: true,
                                                staticBackgroundColor: getDropBackgroundColor(drop)
                                            )
                                        } else {
                                            // Fallback for items without drop data
                                            RoundedRectangle(cornerRadius: 16)
                                                .fill(Color.white.opacity(0.1))
                                                .frame(width: cardWidth, height: cardWidth * 1.5)
                                                .overlay(
                                                    Text("Item \(item.id)")
                                                        .font(.system(size: 12))
                                                        .foregroundColor(.gray)
                                                )
                                        }
                                    }
                                }
                            }
                            
                            if let currency = offer.currencyOffered, currency > 0 {
                                HStack(spacing: 10) {
                                    AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                    } placeholder: {
                                        Image(systemName: "dollarsign.circle.fill")
                                            .resizable()
                                            .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
                                    }
                                    .frame(width: 24, height: 24)
                                    
                                    Text("+\(InboxView.formatNumber(currency)) coins")
                                        .font(.monumentExtended(size: 16))
                                        .foregroundColor(Color(red: 76/255, green: 175/255, blue: 80/255))
                                        .tracking(0.5)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .background(Color(red: 76/255, green: 175/255, blue: 80/255).opacity(0.15))
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Color(red: 76/255, green: 175/255, blue: 80/255).opacity(0.3), lineWidth: 1)
                                )
                                .frame(maxWidth: .infinity)
                            }
                        }
                        
                        // Exchange Icon
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 32))
                            .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                            .padding(.vertical, 12)
                        
                        // You Will Give Section
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(spacing: 10) {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(Color(red: 255/255, green: 107/255, blue: 107/255))
                                
                                Text("You Will Give")
                                    .font(.monumentExtended(size: 16))
                                    .foregroundColor(.white)
                                    .tracking(0.5)
                            }
                            
                            if offer.requestedItems.isEmpty {
                                Text("No items to give")
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                                    .padding(.vertical, 20)
                            } else {
                                LazyVGrid(columns: [
                                    GridItem(.flexible(), spacing: 12),
                                    GridItem(.flexible(), spacing: 12)
                                ], spacing: 16) {
                                    ForEach(offer.requestedItems) { item in
                                        if let drop = item.drop {
                                            CardView(
                                                card: dropToUserCard(drop),
                                                cardWidth: cardWidth,
                                                cardHeight: cardWidth * 1.5,
                                                onPress: {},
                                                enableScrollAnimation: true,
                                                staticBackgroundColor: getDropBackgroundColor(drop)
                                            )
                                        } else {
                                            // Fallback for items without drop data
                                            RoundedRectangle(cornerRadius: 16)
                                                .fill(Color.white.opacity(0.1))
                                                .frame(width: cardWidth, height: cardWidth * 1.5)
                                                .overlay(
                                                    Text("Item \(item.id)")
                                                        .font(.system(size: 12))
                                                        .foregroundColor(.gray)
                                                )
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(20)
                }
                .frame(maxHeight: 500)
                
                // Action Buttons
                HStack(spacing: 12) {
                    Button(action: onCancel) {
                        Text("Cancel")
                            .font(.monumentExtended(size: 14))
                            .foregroundColor(.white)
                            .tracking(0.5)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.white.opacity(0.08))
                            .cornerRadius(12)
                    }
                    .disabled(isAccepting)
                    
                    Button(action: onConfirm) {
                        HStack(spacing: 8) {
                            if isAccepting {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 22))
                                Text("Accept")
                                    .font(.monumentExtended(size: 14))
                            }
                        }
                        .foregroundColor(.white)
                        .tracking(0.5)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    Color(red: 76/255, green: 175/255, blue: 80/255),
                                    Color(red: 69/255, green: 160/255, blue: 73/255),
                                    Color(red: 56/255, green: 142/255, blue: 60/255)
                                ]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(12)
                    }
                    .disabled(isAccepting)
                    .frame(maxWidth: .infinity)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(20)
                .padding(.top, 16)
                .overlay(
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color.white.opacity(0.1)),
                    alignment: .top
                )
            }
            .background(Color.black)
            .cornerRadius(24)
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.3), lineWidth: 1)
            )
            .padding(20)
            .frame(maxWidth: 500)
        }
    }
}

// MARK: - Response Models for Supabase
struct TradeOfferResponse: Codable {
    let id: String
    let proposerUserId: String
    let receiverUserId: String
    let proposerCurrencyOffered: Double?
    let status: String
    let createdAt: String
    let profiles: ProfileStub?
    let tradeOfferDropItems: [TradeOfferDropItemResponse]?
    let tradeInteractions: [TradeInteractionResponse]?
    
    enum CodingKeys: String, CodingKey {
        case id
        case proposerUserId = "proposer_user_id"
        case receiverUserId = "receiver_user_id"
        case proposerCurrencyOffered = "proposer_currency_offered"
        case status
        case createdAt = "created_at"
        case profiles
        case tradeOfferDropItems = "trade_offer_drop_items"
        case tradeInteractions = "trade_interactions"
    }
}

struct TradeOfferDropItemResponse: Codable {
    let id: Int
    let itemRole: String
    let userDropId: Int?
    let userDrops: DropDetails?
    
    enum CodingKeys: String, CodingKey {
        case id
        case itemRole = "item_role"
        case userDropId = "user_drop_id"
        case userDrops = "user_drops"
    }
}

struct TradeInteractionResponse: Codable {
    let id: Int
    let messageText: String?
    let actionType: String
    
    enum CodingKeys: String, CodingKey {
        case id
        case messageText = "message_text"
        case actionType = "action_type"
    }
}

#Preview {
    InboxView()
}
