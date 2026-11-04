import SwiftUI

struct UnopenedDropsModal: View {
    let drops: [UnopenedDrop]
    @Binding var isVisible: Bool
    let onClose: () -> Void
    let onOpenDrop: (Int) -> Void
    
    var body: some View {
        if isVisible {
            ZStack {
                Color.black.opacity(0.8)
                    .ignoresSafeArea()
                    .onTapGesture {
                        onClose()
                    }
                
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        Text("Unopened Drops")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                        
                        Spacer()
                        
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.title2)
                                .foregroundColor(.white)
                                .padding(8)
                        }
                    }
                    .padding()
                    
                    // Drops List
                    if drops.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "tray")
                                .font(.system(size: 48))
                                .foregroundColor(.gray)
                            Text("No unopened drops")
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 16) {
                                ForEach(drops) { drop in
                                    UnopenedDropCard(drop: drop) {
                                        onOpenDrop(drop.id)
                                    }
                                }
                            }
                            .padding()
                        }
                    }
                }
                .background(Color(red: 30/255, green: 30/255, blue: 30/255))
                .cornerRadius(20)
                .padding()
            }
            .transition(.opacity)
        }
    }
}

struct UnopenedDropCard: View {
    let drop: UnopenedDrop
    let onOpen: () -> Void
    
    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 16) {
                // Drop Image
                CachedAsyncImage(url: URL(string: drop.imageUrl ?? "")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.3))
                }
                .frame(width: 80, height: 80)
                .cornerRadius(12)
                
                // Drop Info
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mystery Drop")
                        .font(.headline)
                        .foregroundColor(.white)
                    
                    Text("Tap to reveal")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundColor(.gray)
            }
            .padding()
            .background(Color(red: 42/255, green: 42/255, blue: 42/255))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    UnopenedDropsModal(
        drops: [],
        isVisible: .constant(true),
        onClose: {},
        onOpenDrop: { _ in }
    )
}

