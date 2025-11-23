import Foundation
import SwiftUI

// MARK: - Example Usage

/// Example: Using @Query in a View
struct ExampleProfileView: View {
    @Query(
        queryKey: "user-profile",
        queryFn: {
            try await ProfileService.shared.fetchUserProfile(userId: "user-id")
        },
        options: QueryOptions(staleTime: 120, cacheTime: 300)
    ) var profileQuery
    
    var body: some View {
        Group {
            switch profileQuery {
            case .idle, .loading:
                ProgressView()
            case .success(let profile):
                VStack {
                    Text(profile.username ?? "Unknown")
                    Text("Rating: \(profile.auxRating ?? 0)")
                }
            case .error(let error):
                VStack {
                    Text("Error: \(error.localizedDescription)")
                    Button("Retry") {
                        Task {
                            await $profileQuery.refetch()
                        }
                    }
                }
            }
        }
    }
}

/// Example: Using @Query with parameters
struct ExampleDropsView: View {
    let userId: String
    
    // Use a computed property to create the query key and function
    private var queryKey: String {
        "user-drops-\(userId)"
    }
    
    private func queryFn() async throws -> [OpenedDrop] {
        try await DropService.shared.fetchOpenedDrops(userId: userId)
    }
    
    @Query(
        queryKey: "user-drops-placeholder", // Will be set in onAppear
        queryFn: {
            // This won't be used, we'll refetch with correct key
            try await DropService.shared.fetchOpenedDrops(userId: "")
        }
    ) var dropsQuery
    
    var body: some View {
        Group {
            if dropsQuery.isLoading {
                ProgressView()
            } else if let drops = dropsQuery.data {
                List(drops) { drop in
                    Text(drop.trackName ?? "Unknown")
                }
            } else if let error = dropsQuery.error {
                Text("Error: \(error.localizedDescription)")
            }
        }
        .refreshable {
            await $dropsQuery.refetch()
        }
        .onAppear {
            // Note: This is a limitation - @Query doesn't support dynamic keys well
            // In practice, you'd use QueryManager directly or create a ViewModel
        }
    }
}

/// Example: Manual query management in ViewModel
@MainActor
class ExampleViewModel: ObservableObject {
    @Published var profile: UserProfile?
    @Published var isLoading = false
    @Published var error: Error?
    
    private let manager = QueryManager.shared
    
    func loadProfile(userId: String) async {
        isLoading = true
        error = nil
        
        let result = await manager.execute(
            queryKey: "profile-\(userId)",
            queryFn: {
                try await ProfileService.shared.fetchUserProfile(userId: userId)
            }
        )
        
        switch result {
        case .success(let profile):
            self.profile = profile
        case .error(let err):
            self.error = err
        case .loading, .idle:
            break
        }
        
        isLoading = false
    }
    
    func refreshProfile(userId: String) async {
        await manager.refetch(
            queryKey: "profile-\(userId)",
            queryFn: {
                try await ProfileService.shared.fetchUserProfile(userId: userId)
            }
        )
        await loadProfile(userId: userId)
    }
}

