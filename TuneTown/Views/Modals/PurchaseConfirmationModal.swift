import SwiftUI

struct PurchaseConfirmationModal: View {
    @Binding var isVisible: Bool
    @ObservedObject var viewModel: HomeViewModel
    @State private var quantityText: String = "1"
    
    var selectedCrate: ArtistCrate? {
        viewModel.selectedCrate
    }
    
    var maxAffordable: Int {
        guard let crate = selectedCrate, let currency = viewModel.inGameCurrency else { return 0 }
        return Int(currency / Double(crate.price))
    }
    
    var totalCost: Int {
        guard let crate = selectedCrate else { return 0 }
        return crate.price * viewModel.purchaseQuantity
    }
    
    var canPurchase: Bool {
        guard let crate = selectedCrate,
              let currency = viewModel.inGameCurrency,
              viewModel.purchaseQuantity > 0 else { return false }
        return currency >= Double(totalCost) && viewModel.purchaseQuantity <= maxAffordable
    }
    
    var body: some View {
        if isVisible, let crate = selectedCrate {
            ZStack {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .onTapGesture {
                        closeModal(reopenShop: viewModel.shouldReopenShopAfterConfirm)
                    }
                
                VStack(spacing: 0) {
                    // Handle
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray)
                        .frame(width: 40, height: 5)
                        .padding(.top, 12)
                        .padding(.bottom, 20)
                    
                    ScrollView {
                        VStack(spacing: 24) {
                            // Artist Info
                            VStack(spacing: 16) {
                                ZStack(alignment: .topLeading) {
                                    if let imageUrl = crate.imageUrl {
                                        AsyncImage(url: URL(string: imageUrl)) { image in
                                            image
                                                .resizable()
                                                .aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            Color.gray.opacity(0.3)
                                        }
                                        .frame(width: 90, height: 90)
                                        .cornerRadius(12)
                                        .offset(x: 15, y: -15)
                                    }
                                    
                                    AsyncImage(url: Bundle.main.url(forResource: "crate-icon", withExtension: "png")) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                    } placeholder: {
                                        Image(systemName: "cube.box.fill")
                                            .resizable()
                                            .foregroundColor(.brown)
                                    }
                                    .frame(width: 180, height: 180)
                                }
                                .frame(width: 180, height: 180)
                                
                                Text(crate.artistName)
                                    .font(.monumentExtended(size: 24))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .padding(.horizontal, 20)
                                
                                CurrencyDisplay(
                                    amount: Double(totalCost),
                                    size: .large
                                )
                            }
                            
                            // Quantity Selector
                            VStack(spacing: 12) {
                                Text("Quantity")
                                    .font(.monumentExtended(size: 16))
                                    .foregroundColor(.white)
                                
                                HStack(spacing: 32) {
                                    // Decrease Button
                                    Button(action: {
                                        viewModel.purchaseQuantity = max(0, viewModel.purchaseQuantity - 1)
                                        quantityText = "\(viewModel.purchaseQuantity)"
                                    }) {
                                        LinearGradient(
                                            colors: viewModel.purchaseQuantity <= 0
                                                ? [Color.gray, Color.gray]
                                                : [
                                                    Color(red: 1.0, green: 0.43, blue: 0.78),
                                                    Color(red: 0.5, green: 0.42, blue: 1.0)
                                                ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                        .frame(width: 44, height: 44)
                                        .cornerRadius(22)
                                        .overlay(
                                            Image(systemName: "minus")
                                                .foregroundColor(.white)
                                        )
                                    }
                                    .disabled(viewModel.purchaseQuantity <= 0)
                                    .opacity(viewModel.purchaseQuantity <= 0 ? 0.5 : 1.0)
                                    
                                    // Quantity Text Input
                                    TextField("", text: $quantityText)
                                        .keyboardType(.numberPad)
                                        .font(.monumentExtended(size: 28))
                                        .foregroundColor(.white)
                                        .multilineTextAlignment(.center)
                                        .frame(minWidth: 50)
                                        .onChange(of: quantityText) { newValue in
                                            if newValue.isEmpty {
                                                viewModel.purchaseQuantity = 0
                                                return
                                            }
                                            if let numValue = Int(newValue), numValue >= 1 {
                                                viewModel.purchaseQuantity = min(numValue, maxAffordable)
                                                quantityText = "\(viewModel.purchaseQuantity)"
                                            }
                                        }
                                    
                                    // Increase Button
                                    Button(action: {
                                        viewModel.purchaseQuantity = min(viewModel.purchaseQuantity + 1, maxAffordable)
                                        quantityText = "\(viewModel.purchaseQuantity)"
                                    }) {
                                        LinearGradient(
                                            colors: viewModel.purchaseQuantity >= maxAffordable
                                                ? [Color.gray, Color.gray]
                                                : [
                                                    Color(red: 1.0, green: 0.43, blue: 0.78),
                                                    Color(red: 0.5, green: 0.42, blue: 1.0)
                                                ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                        .frame(width: 44, height: 44)
                                        .cornerRadius(22)
                                        .overlay(
                                            Image(systemName: "plus")
                                                .foregroundColor(.white)
                                        )
                                    }
                                    .disabled(viewModel.purchaseQuantity >= maxAffordable)
                                    .opacity(viewModel.purchaseQuantity >= maxAffordable ? 0.5 : 1.0)
                                }
                                
                                Text("Max: \(maxAffordable)")
                                    .font(.monumentExtended(size: 14))
                                    .foregroundColor(.gray)
                            }
                            
                            // Insufficient Funds Warning
                            if let currency = viewModel.inGameCurrency, currency < Double(crate.price) {
                                HStack {
                                    Image(systemName: "exclamationmark.circle")
                                        .foregroundColor(Color(red: 1.0, green: 0.42, blue: 0.42))
                                    Text("You need \(Int(Double(crate.price) - currency)) more coins")
                                        .font(.monumentExtended(size: 14))
                                        .foregroundColor(Color(red: 1.0, green: 0.42, blue: 0.42))
                                }
                                .padding()
                                .background(Color(red: 1.0, green: 0.42, blue: 0.42).opacity(0.1))
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Color(red: 1.0, green: 0.42, blue: 0.42).opacity(0.3), lineWidth: 1)
                                )
                            }
                            
                            // Action Buttons
                            HStack(spacing: 12) {
                                Button(action: {
                                    closeModal(reopenShop: viewModel.shouldReopenShopAfterConfirm)
                                }) {
                                    Text("Cancel")
                                        .font(.monumentExtended(size: 16))
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 14)
                                        .background(Color.gray.opacity(0.3))
                                        .cornerRadius(12)
                                }
                                
                                Button(action: {
                                    Task {
                                        do {
                                            try await viewModel.purchaseCrate(crate: crate, quantity: viewModel.purchaseQuantity)
                                            closeModal(reopenShop: false)
                                            viewModel.isGetSongsModalVisible = false
                                        } catch {
                                            // Error handling would show alert
                                            print("Purchase error: \(error)")
                                        }
                                    }
                                }) {
                                    if viewModel.isPurchasing {
                                        HStack(spacing: 8) {
                                            ProgressView()
                                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                                .scaleEffect(0.8)
                                            Text("Processing...")
                                                .font(.monumentExtended(size: 16))
                                                .lineLimit(1)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    } else {
                                        Text("Buy")
                                            .font(.monumentExtended(size: 16))
                                    }
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    LinearGradient(
                                        colors: canPurchase && !viewModel.isPurchasing
                                            ? [
                                                Color(red: 1.0, green: 0.43, blue: 0.78),
                                                Color(red: 0.5, green: 0.42, blue: 1.0),
                                                Color(red: 0.31, green: 0.27, blue: 0.90)
                                            ]
                                            : [Color.gray, Color.gray],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(12)
                                .disabled(!canPurchase || viewModel.isPurchasing)
                                .opacity((canPurchase && !viewModel.isPurchasing) ? 1.0 : 0.5)
                            }
                        }
                        .padding(24)
                    }
                }
                .background(Color.black)
                .cornerRadius(24, corners: [.topLeft, .topRight])
            }
            .transition(.move(edge: .bottom))
            .onAppear {
                quantityText = "\(viewModel.purchaseQuantity)"
            }
        }
    }
    
    private func closeModal(reopenShop: Bool) {
        isVisible = false
        viewModel.shouldReopenShopAfterConfirm = false
        if reopenShop {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                viewModel.isGetSongsModalVisible = true
            }
        }
    }
}

#Preview {
    PurchaseConfirmationModal(
        isVisible: .constant(true),
        viewModel: HomeViewModel()
    )
}

