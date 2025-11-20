import SwiftUI

struct GetSongsModal: View {
    @Binding var isVisible: Bool
    @ObservedObject var viewModel: HomeViewModel
    @FocusState private var isSearchFocused: Bool
    
    var body: some View {
        if isVisible {
            ZStack {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .onTapGesture {
                        isVisible = false
                        viewModel.searchQuery = ""
                    }
                
                VStack(spacing: 0) {
                    // Handle
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray)
                        .frame(width: 40, height: 5)
                        .padding(.top, 12)
                        .padding(.bottom, 20)
                    
                    // Close Button
                    HStack {
                        Spacer()
                        Button(action: {
                            isVisible = false
                            viewModel.searchQuery = ""
                        }) {
                            Image(systemName: "xmark")
                                .font(.title2)
                                .foregroundColor(.white)
                                .padding(4)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    
                    // Header
                    VStack(spacing: 12) {
                        Text("Artist Shop")
                            .font(.custom("MonumentExtended-Regular", size: 24))
                            .foregroundColor(.white)
                        
                        CurrencyDisplay(
                            amount: viewModel.inGameCurrency ?? 0,
                            size: .medium
                        )
                    }
                    .padding(.bottom, 16)
                    
                    // Search Bar
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                            .padding(.leading, 12)
                        
                        TextField("Search for artists...", text: $viewModel.searchQuery)
                            .font(.custom("MonumentExtended-Regular", size: 16))
                            .foregroundColor(.white)
                            .focused($isSearchFocused)
                            .padding(.vertical, 10)
                        
                        if !viewModel.searchQuery.isEmpty {
                            Button(action: {
                                viewModel.searchQuery = ""
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.gray)
                                    .padding(.trailing, 12)
                            }
                        }
                    }
                    .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                    .cornerRadius(12)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    
                    // Artist Crates List
                    if viewModel.isLoadingArtists {
                        VStack(spacing: 12) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                            Text("Searching artists...")
                                .font(.custom("MonumentExtended-Regular", size: 16))
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                    } else if viewModel.artistCrates.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: viewModel.searchQuery.count >= 2 ? "magnifyingglass" : "music.note")
                                .font(.system(size: 48))
                                .foregroundColor(.gray)
                            Text(viewModel.searchQuery.count >= 2 ? "No artists found" : "Search for an artist to get started")
                                .font(.custom("MonumentExtended-Regular", size: 16))
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(viewModel.artistCrates) { crate in
                                    ArtistCrateCard(crate: crate) {
                                        viewModel.selectedCrate = crate
                                        viewModel.purchaseQuantity = 1
                                        let maxAffordable = (viewModel.inGameCurrency ?? 0) / crate.price
                                        viewModel.purchaseQuantity = max(1, min(1, maxAffordable))
                                        viewModel.shouldReopenShopAfterConfirm = true
                                        isVisible = false
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            viewModel.isConfirmModalVisible = true
                                        }
                                    }
                                }
                            }
                            .padding()
                        }
                    }
                }
                .background(Color.black)
                .cornerRadius(24, corners: [.topLeft, .topRight])
                .frame(maxHeight: UIScreen.main.bounds.height * 0.95)
            }
            .transition(.move(edge: .bottom))
        }
    }
}

struct ArtistCrateCard: View {
    let crate: ArtistCrate
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Crate Image
                ZStack(alignment: .topLeading) {
                    if let imageUrl = crate.imageUrl {
                        AsyncImage(url: URL(string: imageUrl)) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Color.gray.opacity(0.3)
                        }
                        .frame(width: 45, height: 45)
                        .cornerRadius(8)
                        .offset(x: -8, y: -8)
                    }
                    
                    Image(systemName: "cube.box.fill")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 90, height: 90)
                        .foregroundColor(.brown)
                }
                .frame(width: 90, height: 90)
                
                // Crate Info
                VStack(alignment: .leading, spacing: 4) {
                    Text(crate.artistName)
                        .font(.custom("MonumentExtended-Regular", size: 18))
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                        .lineLimit(2)
                    
                    CurrencyDisplay(
                        amount: crate.price,
                        size: .small,
                        showIcon: true,
                        centered: false
                    )
                }
                
                Spacer()
            }
            .padding(12)
            .background(Color(red: 42/255, green: 42/255, blue: 42/255))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

#Preview {
    GetSongsModal(
        isVisible: .constant(true),
        viewModel: HomeViewModel()
    )
}

