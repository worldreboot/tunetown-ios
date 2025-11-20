import SwiftUI
import Supabase

struct HomeView: View {
    var onSettingsPress: (() -> Void)? = nil
    
    @StateObject private var viewModel = HomeViewModel()
    @State private var currentUserId: String?
    @State private var hoverAnimationY: CGFloat = 0
    @State private var wallWidth: CGFloat = UIScreen.main.bounds.width - 30
    @State private var wallHeight: CGFloat = 500
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        // App Title
                        Text("tune64")
                            .font(.custom("MonumentExtended-Regular", size: min(UIScreen.main.bounds.width * 0.22, 80)))
                            .foregroundColor(.white)
                            .padding(.top, 20)
                            .padding(.bottom, 12)
                        
                        // App Icons & Tooltips
                        VStack(spacing: 0) {
                            ZStack(alignment: .top) {
                                // App Icon (Currency Icon)
                                Button(action: {
                                    // Navigate to rhythm-game
                                }) {
                                    AsyncImage(url: Bundle.main.url(forResource: "currency", withExtension: "png")) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                    } placeholder: {
                                        Image(systemName: "dollarsign.circle.fill")
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                    }
                                    .frame(width: 200, height: 200)
                                    .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
                                    .offset(y: hoverAnimationY)
                                }
                                
                                // Zero Coins Tooltip
                                if (viewModel.inGameCurrency ?? 0) == 0 && !viewModel.isTooltipDismissed {
                                    TooltipView(
                                        text: "Tap to earn coins",
                                        color: Color(red: 1.0, green: 0.84, blue: 0.0),
                                        isDismissed: $viewModel.isTooltipDismissed
                                    )
                                    .offset(y: hoverAnimationY + 220)
                                }
                            }
                        }
                        .frame(height: 240)
                        .onAppear {
                            withAnimation(Animation.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                                hoverAnimationY = -20
                            }
                        }
                        
                        // Featured Crates Section
                        if !viewModel.purchasedCrates.isEmpty {
                            VStack {
                                // Crates Tooltip
                                if !viewModel.isCratesTooltipDismissed {
                                    TooltipView(
                                        text: "Tap to open drop",
                                        color: Color(red: 1.0, green: 0.84, blue: 0.0),
                                        isDismissed: $viewModel.isCratesTooltipDismissed
                                    )
                                    .padding(.bottom, 8)
                                }
                                
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 16) {
                                        ForEach(viewModel.purchasedCrates) { crate in
                                            CrateItemView(
                                                crate: crate,
                                                isUnboxing: viewModel.isUnboxing == (crate.originalPurchaseId?.description ?? crate.id)
                                            ) {
                                                // Navigate to crate details
                                                // For now, handle unboxing directly
                                                if !crate.isOpened {
                                                    Task {
                                                        do {
                                                            try await viewModel.unboxCrate(
                                                                purchaseId: crate.originalPurchaseId ?? Int(crate.id) ?? 0,
                                                                crateId: crate.crateId,
                                                                individualCrateId: crate.id
                                                            )
                                                        } catch {
                                                            print("Unbox error: \(error)")
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                }
                            }
                            .padding(.bottom, 16)
                        }
                        
                        // Currency Display and Get Songs Button
                        VStack(spacing: 16) {
                            // 100 Coins Tooltip
                            if (viewModel.inGameCurrency ?? 0) == 100 && !viewModel.isHundredCoinsTooltipDismissed {
                                TooltipView(
                                    text: "Purchase an artist crate to open for a drop!",
                                    color: Color(red: 127/255, green: 108/255, blue: 255/255),
                                    isDismissed: $viewModel.isHundredCoinsTooltipDismissed
                                )
                            }
                            
                            CurrencyDisplay(
                                amount: viewModel.inGameCurrency ?? 0,
                                size: .large
                            )
                            
                            Button(action: {
                                viewModel.isGetSongsModalVisible = true
                            }) {
                                HStack {
                                    Image(systemName: "music.note")
                                    Text("Get Songs")
                                        .font(.custom("MonumentExtended-Regular", size: 16))
                                }
                                .foregroundColor(.white)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 36)
                                .background(
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            Color(red: 1.0, green: 0.43, blue: 0.78),
                                            Color(red: 0.5, green: 0.42, blue: 1.0),
                                            Color(red: 0.31, green: 0.27, blue: 0.90)
                                        ]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(25)
                            }
                        }
                        .padding(.vertical, 20)
                        
                        // Discord Button
                        Button(action: {
                            if let url = URL(string: "https://discord.gg/6fngzdpDt7") {
                                UIApplication.shared.open(url)
                            }
                        }) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 32, height: 32)
                                .foregroundColor(Color(red: 0.35, green: 0.40, blue: 0.95))
                        }
                        .padding(.bottom, 40)
                    }
                    .padding(.horizontal, 20)
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                Task {
                    await loadInitialData()
                }
            }
            .onChange(of: viewModel.inGameCurrency) { _ in
                viewModel.resetTooltips()
            }
        }
        .sheet(isPresented: $viewModel.isGetSongsModalVisible) {
            GetSongsModal(isVisible: $viewModel.isGetSongsModalVisible, viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.isConfirmModalVisible) {
            PurchaseConfirmationModal(isVisible: $viewModel.isConfirmModalVisible, viewModel: viewModel)
        }
        .overlay {
            // Drop Reveal Modal
            if viewModel.isModalVisible, let drop = viewModel.selectedDrop {
                DropRevealModal(
                    drop: drop,
                    isVisible: $viewModel.isModalVisible,
                    onClose: {
                        viewModel.isModalVisible = false
                    },
                    onNextDrop: {
                        let nextIndex = viewModel.currentUnopenedIndex + 1
                        if nextIndex < viewModel.unopenedDrops.count {
                            viewModel.isModalVisible = false
                            viewModel.currentUnopenedIndex = nextIndex
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                Task {
                                    await viewModel.openDrop(dropId: viewModel.unopenedDrops[nextIndex].id)
                                }
                            }
                        } else {
                            viewModel.isModalVisible = false
                        }
                    },
                    hasNextDrop: viewModel.currentUnopenedIndex < viewModel.unopenedCount - 1
                )
            }
            
            // Unopened Drops Modal
            UnopenedDropsModal(
                drops: viewModel.unopenedDrops,
                isVisible: $viewModel.isUnopenedModalVisible,
                onClose: {
                    viewModel.isUnopenedModalVisible = false
                },
                onOpenDrop: { dropId in
                    let index = viewModel.unopenedDrops.firstIndex { $0.id == dropId }
                    if let index = index {
                        viewModel.currentUnopenedIndex = index
                    }
                    Task {
                        await viewModel.openDrop(dropId: dropId)
                    }
                }
            )
        }
    }
    
    private func loadInitialData() async {
        // Get current user
        do {
            let session = try await SupabaseManager.client.auth.session
            currentUserId = session.user.id
            viewModel.setUserId(session.user.id)
            
            // Load all data in parallel
            async let profileTask = viewModel.loadProfile()
            async let dropsTask = viewModel.loadDrops()
            async let cratesTask = viewModel.loadCrates()
            async let topArtistsTask = viewModel.loadTopArtists()
            async let lastfmTask = viewModel.checkLastfmConnection()
            
            await profileTask
            await dropsTask
            await cratesTask
            await topArtistsTask
            await lastfmTask
            
            // Load trade wall after profile is loaded
            await viewModel.loadTradeWall(wallWidth: wallWidth, wallHeight: wallHeight)
        } catch {
            print("Error loading initial data: \(error)")
        }
    }
}

#Preview {
    HomeView()
}
