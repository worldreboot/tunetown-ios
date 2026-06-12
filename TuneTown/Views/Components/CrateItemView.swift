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
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                // Artist Image Background
                if let artistImage = crate.artistImage {
                    AsyncImage(url: URL(string: artistImage)) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Color.gray.opacity(0.3)
                    }
                    .frame(width: 70, height: 70)
                    .cornerRadius(12)
                    .offset(x: 8, y: 8)
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 70, height: 70)
                        .offset(x: 8, y: 8)
                }
                
                // Crate Icon Overlay
                AsyncImage(url: Bundle.main.url(forResource: "crate-icon", withExtension: "png")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } placeholder: {
                    Image(systemName: "cube.box.fill")
                        .resizable()
                        .foregroundColor(Color.brown)
                }
                .frame(width: 140, height: 140)
            }
            .frame(width: 125, height: 120)
            .padding(.top, 50)
            
            if isUnboxing {
                HStack(spacing: 6) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                        .scaleEffect(0.8)
                    Text("Unboxing...")
                        .font(.monumentExtended(size: 10))
                        .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                }
                .padding(.top, 4)
            }
        }
        .padding(12)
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
                dropPool: []
            ),
            isUnboxing: false,
            onTap: {}
        )
    }
    .padding()
    .background(Color.black)
}
