import SwiftUI
import StoreKit

/// Sheet that sells coin packs and the one-time starter pack.
struct CoinShopView: View {
    /// Called with the new balance after coins are credited.
    var onBalanceChanged: ((Int) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = CoinStoreService.shared
    @State private var message: String?
    @State private var messageIsError = false

    private let pink = Color(red: 1.0, green: 0.43, blue: 0.78)
    private let purple = Color(red: 0.5, green: 0.42, blue: 1.0)
    private let indigo = Color(red: 0.31, green: 0.27, blue: 0.90)
    private let gold = Color(red: 1.0, green: 0.84, blue: 0.0)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    header

                    if store.isLoading && store.coinPacks.isEmpty {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .padding(.top, 40)
                    } else if store.coinPacks.isEmpty && store.starterPack == nil {
                        Text("The coin shop isn't available right now. Try again later.")
                            .font(.monumentExtended(size: 14))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.top, 40)
                    } else {
                        if let starter = store.starterPack, !store.ownsStarterPack {
                            starterPackCard(starter)
                        }
                        ForEach(Array(store.coinPacks.enumerated()), id: \.element.id) { index, product in
                            coinPackRow(product, badge: badge(forIndex: index))
                        }
                    }

                    if let message {
                        Text(message)
                            .font(.monumentExtended(size: 13))
                            .foregroundColor(messageIsError ? Color(red: 1.0, green: 0.42, blue: 0.42) : .green)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Text("Coins are used to open crates in Tune64. Purchases are non-refundable except as required by law.")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }
                .padding(20)
            }
        }
        .task {
            await store.loadProducts()
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack {
            Text("Get Coins")
                .font(.monumentExtended(size: 24))
                .foregroundColor(.white)
            Spacer()
            Button(action: { dismiss() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.1))
                    .clipShape(Circle())
            }
        }
    }

    private func starterPackCard(_ product: Product) -> some View {
        VStack(spacing: 12) {
            Text("STARTER PACK")
                .font(.monumentExtended(size: 12))
                .foregroundColor(gold)
                .tracking(2)
            HStack(spacing: 8) {
                coinPile(for: product)
                Text("\(CoinStoreService.coins(for: product).formatted())")
                    .font(.monumentExtended(size: 32))
                    .foregroundColor(.white)
            }
            Text("10 crates' worth of coins. One time only.")
                .font(.monumentExtended(size: 13))
                .foregroundColor(.white.opacity(0.8))
            buyButton(product, title: product.displayPrice, prominent: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [pink.opacity(0.35), indigo.opacity(0.35)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(gold.opacity(0.6), lineWidth: 1.5))
    }

    private func coinPackRow(_ product: Product, badge: String?) -> some View {
        HStack(spacing: 8) {
            coinPile(for: product)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(CoinStoreService.coins(for: product).formatted()) coins")
                    .font(.monumentExtended(size: 16))
                    .foregroundColor(.white)
                if let badge {
                    Text(badge)
                        .font(.monumentExtended(size: 10))
                        .foregroundColor(.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(gold)
                        .cornerRadius(6)
                }
            }
            Spacer(minLength: 0)
            buyButton(product, title: product.displayPrice, prominent: false)
                .frame(width: 92)
        }
        .padding(16)
        .background(Color.white.opacity(0.06))
        .cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    private func coinPile(for product: Product) -> some View {
        Image("coin-pile-\(CoinStoreService.coins(for: product))")
            .resizable()
            .scaledToFit()
            .frame(width: 52, height: 52)
            .accessibilityHidden(true)
    }

    private func buyButton(_ product: Product, title: String, prominent: Bool) -> some View {
        let busy = store.purchasingProductId == product.id
        let disabled = store.purchasingProductId != nil
        return Button(action: { buy(product) }) {
            Group {
                if busy {
                    ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white))
                } else {
                    Text(title).font(.monumentExtended(size: prominent ? 18 : 14))
                }
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, prominent ? 14 : 10)
            .background(
                LinearGradient(colors: [pink, purple, indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .cornerRadius(12)
        }
        .disabled(disabled)
        .opacity(disabled && !busy ? 0.5 : 1)
    }

    /// The packs are sorted smallest first; flag the ones that are better value.
    private func badge(forIndex index: Int) -> String? {
        switch index {
        case 1: return "MOST POPULAR"
        case 3: return "BEST VALUE"
        default: return nil
        }
    }

    private func buy(_ product: Product) {
        message = nil
        Task {
            do {
                switch try await store.purchase(product) {
                case .credited(let coins, let balance):
                    show("+\(coins.formatted()) coins added!", error: false)
                    onBalanceChanged?(balance)
                case .alreadyCredited:
                    show("These coins were already added to your account.", error: false)
                case .pending:
                    show("Your purchase is waiting for approval. Coins will be added once it goes through.", error: false)
                case .cancelled:
                    break
                }
            } catch {
                show(error.localizedDescription, error: true)
            }
        }
    }

    private func show(_ text: String, error: Bool) {
        message = text
        messageIsError = error
    }
}

#Preview {
    CoinShopView()
}
