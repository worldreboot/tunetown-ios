# Query Pattern for SwiftUI

A React Query-inspired data fetching and caching library for SwiftUI, providing automatic caching, refetching, and state management.

## Features

- ✅ **Automatic Caching** - Data is cached automatically with configurable stale/cache times
- ✅ **Stale-While-Revalidate** - Show cached data immediately while fetching fresh data in background
- ✅ **Automatic Refetching** - Refetch on app foreground and network reconnect
- ✅ **Retry Logic** - Automatic retry with exponential backoff
- ✅ **Type-Safe** - Full type safety with Swift generics
- ✅ **SwiftUI Integration** - `@Query` property wrapper for easy use in views
- ✅ **ViewModel Support** - Helper methods for use in ViewModels

## Quick Start

### Using @Query in a View

```swift
struct ProfileView: View {
    @Query(
        queryKey: "user-profile",
        queryFn: {
            try await ProfileService.shared.fetchUserProfile(userId: "user-id")
        }
    ) var profileQuery
    
    var body: some View {
        Group {
            switch profileQuery {
            case .idle, .loading:
                ProgressView()
            case .success(let profile):
                Text(profile.username ?? "Unknown")
            case .error(let error):
                Text("Error: \(error.localizedDescription)")
            }
        }
    }
}
```

### Using Query in a ViewModel

```swift
@MainActor
class HomeViewModel: ObservableObject {
    @Published var profile: UserProfile?
    @Published var isLoading = false
    
    func loadProfile(userId: String) async {
        await executeQuery(
            queryKey: "profile-\(userId)",
            queryFn: {
                try await ProfileService.shared.fetchUserProfile(userId: userId)
            },
            onSuccess: { [weak self] profile in
                self?.profile = profile
                self?.isLoading = false
            },
            onError: { [weak self] error in
                print("Error: \(error)")
                self?.isLoading = false
            }
        )
    }
}
```

### Manual Query Management

```swift
let manager = QueryManager.shared

let result = await manager.execute(
    queryKey: "user-drops",
    queryFn: {
        try await DropService.shared.fetchOpenedDrops(userId: userId)
    },
    options: QueryOptions(staleTime: 60, cacheTime: 300)
)

switch result {
case .success(let drops):
    // Use drops
case .error(let error):
    // Handle error
case .loading, .idle:
    break
}
```

## Configuration Options

### QueryOptions

```swift
QueryOptions(
    staleTime: 60,              // Data is fresh for 60 seconds
    cacheTime: 300,             // Cache persists for 5 minutes
    refetchOnWindowFocus: true,  // Refetch when app becomes active
    refetchOnReconnect: true,    // Refetch on network reconnect
    keepPreviousData: true,      // Show old data while refetching
    retry: true,                 // Retry on error
    retryCount: 3,               // Max 3 retries
    retryDelay: 1.0              // 1 second between retries
)
```

### Predefined Options

- `.default` - Standard caching behavior
- `.noCache` - No caching, always fetch fresh
- `.alwaysFresh` - Always refetch, but cache briefly

## API Reference

### QueryResult<T>

```swift
enum QueryResult<T> {
    case idle
    case loading
    case success(T)
    case error(Error)
    
    var data: T?           // Get data if available
    var error: Error?      // Get error if available
    var isLoading: Bool    // Check if loading
    var hasData: Bool      // Check if has data
    var hasError: Bool     // Check if has error
}
```

### QueryManager

```swift
// Execute a query
func execute<T: Codable>(
    queryKey: String,
    queryFn: @escaping () async throws -> T,
    options: QueryOptions = .default
) async -> QueryResult<T>

// Refetch a query
func refetch<T: Codable>(
    queryKey: String,
    queryFn: @escaping () async throws -> T,
    options: QueryOptions = .default
) async

// Invalidate a query (remove from cache)
func invalidate(queryKey: String) async
```

### @Query Property Wrapper

```swift
@Query(
    queryKey: String,
    queryFn: @escaping () async throws -> T,
    options: QueryOptions = .default
) var query

// Access result
query.data
query.error
query.isLoading

// Refetch
await query.refetch()

// Invalidate
await query.invalidate()
```

## Best Practices

1. **Use descriptive query keys** - Include parameters in the key:
   ```swift
   queryKey: "user-drops-\(userId)-\(page)"
   ```

2. **Set appropriate stale times** - Data that changes frequently should have shorter stale times:
   ```swift
   QueryOptions(staleTime: 30)  // 30 seconds for frequently changing data
   QueryOptions(staleTime: 300)  // 5 minutes for relatively static data
   ```

3. **Handle errors gracefully** - Always provide user-facing error messages:
   ```swift
   case .error(let error):
       Text("Failed to load data. Please try again.")
   ```

4. **Invalidate after mutations** - After creating/updating data, invalidate related queries:
   ```swift
   await invalidateQuery(queryKey: "user-drops-\(userId)")
   ```

5. **Use refreshable modifier** - For pull-to-refresh:
   ```swift
   .refreshable {
       await query.refetch()
   }
   ```

## Migration from Current Pattern

### Before (Manual State Management)

```swift
@Published var profile: UserProfile?
@Published var isLoadingProfile = false

func loadProfile() async {
    isLoadingProfile = true
    defer { isLoadingProfile = false }
    
    do {
        profile = try await ProfileService.shared.fetchUserProfile(userId: userId)
    } catch {
        print("Error: \(error)")
    }
}
```

### After (Query Pattern)

```swift
@Published var profile: UserProfile?

func loadProfile() async {
    await executeQuery(
        queryKey: "profile-\(userId)",
        queryFn: {
            try await ProfileService.shared.fetchUserProfile(userId: userId)
        },
        onSuccess: { [weak self] profile in
            self?.profile = profile
        }
    )
}
```

Or use `@Query` directly in the view for automatic state management.

