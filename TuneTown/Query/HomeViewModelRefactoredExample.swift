import Foundation
import SwiftUI
import Combine

// MARK: - Example: Refactored HomeViewModel using Query Pattern
// This shows how to migrate from manual state management to the Query pattern

@MainActor
class HomeViewModelRefactored: ObservableObject {
    // User Profile - Using Query pattern
    @Published var userProfile: UserProfile?
    @Published var profileError: Error?
    
    // Drops - Using Query pattern
    @Published var unopenedDrops: [UnopenedDrop] = []
    @Published var openedDrops: [OpenedDrop] = []
    @Published var unopenedCount: Int = 0
    @Published var uniqueOpenedCardCount: Int = 0
    @Published var dropsError: Error?
    
    // Crates - Using Query pattern
    @Published var purchasedCrates: [PurchasedCrate] = []
    @Published var cratesError: Error?
    
    // Other state (unchanged)
    @Published var avatarUrl: String?
    @Published var auxRating: Int?
    @Published var inGameCurrency: Double?
    @Published var userSubscriptionTier: String?
    @Published var auxRank: String?
    @Published var auxRankTier: Int?
    @Published var auxStars: Int = 0
    @Published var isUnboxing: String? = nil
    @Published var unboxedCrates: Set<String> = []
    
    private var currentUserId: String?
    
    func setUserId(_ userId: String?) {
        currentUserId = userId
    }
    
    // MARK: - Refactored Methods using Query Pattern
    
    func loadProfile() async {
        guard let userId = currentUserId else { return }
        
        await executeQuery(
            queryKey: "user-profile-\(userId)",
            queryFn: {
                try await ProfileService.shared.fetchUserProfile(userId: userId)
            },
            options: QueryOptions(staleTime: 120, cacheTime: 300),
            onSuccess: { [weak self] profile in
                guard let self = self else { return }
                self.userProfile = profile
                self.avatarUrl = profile.avatarUrl
                self.auxRating = profile.auxRating
                self.inGameCurrency = profile.inGameCurrency
                self.userSubscriptionTier = profile.subscriptionTier
                self.auxRank = profile.auxRank
                self.auxRankTier = profile.auxRankTier
                self.auxStars = profile.auxStars
                self.profileError = nil
            },
            onError: { [weak self] error in
                self?.profileError = error
                print("Error loading profile: \(error)")
            }
        )
    }
    
    func loadDrops() async {
        guard let userId = currentUserId else { return }
        
        // Load unopened and opened drops in parallel
        async let unopenedTask = QueryManager.shared.execute(
            queryKey: "user-unopened-drops-\(userId)",
            queryFn: {
                try await DropService.shared.fetchUnopenedDrops(userId: userId)
            },
            options: QueryOptions(staleTime: 60, cacheTime: 180)
        )
        
        async let openedTask = QueryManager.shared.execute(
            queryKey: "user-opened-drops-\(userId)",
            queryFn: {
                try await DropService.shared.fetchOpenedDrops(userId: userId)
            },
            options: QueryOptions(staleTime: 60, cacheTime: 180)
        )
        
        let unopenedResult = await unopenedTask
        let openedResult = await openedTask
        
        // Process unopened drops
        switch unopenedResult {
        case .success(let unopened):
            self.unopenedDrops = unopened
            self.unopenedCount = unopened.count
        case .error(let error):
            self.dropsError = error
            print("Error loading unopened drops: \(error)")
        default:
            break
        }
        
        // Process opened drops
        switch openedResult {
        case .success(let opened):
            self.openedDrops = opened
            self.uniqueOpenedCardCount = Set(opened.map { $0.id }).count
        case .error(let error):
            self.dropsError = error
            print("Error loading opened drops: \(error)")
        default:
            break
        }
    }
    
    func loadCrates() async {
        guard let userId = currentUserId else { return }
        
        await executeQuery(
            queryKey: "user-crates-\(userId)",
            queryFn: {
                try await CrateService.shared.fetchPurchasedCrates(userId: userId)
            },
            options: QueryOptions(staleTime: 120, cacheTime: 300),
            onSuccess: { [weak self] crates in
                guard let self = self else { return }
                // Filter out unboxed individual crates
                self.purchasedCrates = crates.filter { crate in
                    !self.unboxedCrates.contains(crate.id)
                }
                self.cratesError = nil
            },
            onError: { [weak self] error in
                self?.cratesError = error
                print("Error loading crates: \(error)")
            }
        )
    }
    
    
    // MARK: - Invalidation after mutations
    
    func invalidateAfterPurchase() async {
        guard let userId = currentUserId else { return }
        await invalidateQuery(queryKey: "user-crates-\(userId)")
        await invalidateQuery(queryKey: "user-profile-\(userId)")
    }
    
    func invalidateAfterOpenDrop() async {
        guard let userId = currentUserId else { return }
        await invalidateQuery(queryKey: "user-unopened-drops-\(userId)")
        await invalidateQuery(queryKey: "user-opened-drops-\(userId)")
        await invalidateQuery(queryKey: "user-profile-\(userId)")
    }
}

