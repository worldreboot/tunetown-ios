import SwiftUI

struct CrateItemView: View {
    let crate: PurchasedCrate
    let isUnboxing: Bool
    let onTap: (() -> Void)?
    
    init(crate: PurchasedCrate, isUnboxing: Bool, onTap: (() -> Void)? = nil) {
        self.crate = crate
        self.isUnboxing = isUnboxing
        self.onTap = onTap
    }
    
    var body: some View {
        Group {
            if let onTap = onTap {
                Button(action: onTap) {
                    crateContent
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                crateContent
            }
        }
    }
    
    private var crateContent: some View {
        VStack(spacing: 6) {
            SceneKitPackView(
                configuration: Pack3DConfiguration(
                    imageUrl: crate.artistImage,
                    prizeImageUrl: crate.artistImage,
                    title: "tune64",
                    artistName: crate.artistName,
                    showsPackLabels: true,
                    cardPreviews: []
                ),
                phase: .idle,
                tilt: .zero
            )
            .frame(width: 160, height: 220)
            .scaleEffect(1.12)
            .allowsHitTesting(false)
            
            if isUnboxing {
                HStack(spacing: 6) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                        .scaleEffect(0.8)
                    Text("Delivery soon")
                        .font(.monumentExtended(size: 10))
                        .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                }
                .padding(.top, 4)
            }
        }
        .frame(width: 178)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

#Preview {
    HStack {
        CrateItemView(
            crate: PurchasedCrate(
                id: "1",
                originalPurchaseId: 1,
                crateId: 1,
                artistName: "Artist Name",
                artistSpotifyId: nil,
                artistImage: nil,
                pricePaid: 100,
                quantity: 1,
                purchasedAt: "",
                unboxedQuantity: 0,
                dropPoolGeneratedAt: nil,
                isOpened: false,
                openedAt: nil,
                predeterminedDrop: nil,
                predeterminedUserDropId: nil,
                generatedCardDesign: nil,
                dropPool: []
            ),
            isUnboxing: false,
            onTap: {}
        )
    }
    .padding()
    .background(Color.black)
}
