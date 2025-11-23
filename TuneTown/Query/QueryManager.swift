import Foundation
import Combine
import UIKit

/// Manages query state, caching, and refetching
@MainActor
class QueryManager {
    static let shared = QueryManager()
    
    private var activeQueries: [String: QueryState] = [:]
    private var cancellables: Set<AnyCancellable> = []
    private let cache = QueryCache.shared
    
    private init() {
        setupAppStateObservers()
    }
    
    /// Execute a query with automatic caching and refetching
    func execute<T: Codable>(
        queryKey: String,
        queryFn: @escaping () async throws -> T,
        options: QueryOptions = .default
    ) async -> QueryResult<T> {
        // Check cache first
        if let cachedEntry = await cache.get(forKey: queryKey) {
            if !cachedEntry.isExpired {
                // Return cached data immediately (stale-while-revalidate)
                if let cachedData: T = cachedEntry.getData() {
                    // If stale, refetch in background
                    if cachedEntry.isStale {
                        Task {
                            await self.refetch(queryKey: queryKey, queryFn: queryFn, options: options)
                        }
                    }
                    
                    return .success(cachedData)
                }
            } else {
                // Remove expired entry
                await cache.remove(forKey: queryKey)
            }
        }
        
        // Check if there's an active query for this key
        if let existingState = activeQueries[queryKey] {
            // Wait for existing query to complete
            if let anyResult = await existingState.waitForResult() {
                // Try to extract the typed result
                switch anyResult {
                case .success(let data):
                    if let typedData = data as? T {
                        return .success(typedData)
                    }
                case .error(let error):
                    return .error(error)
                case .loading:
                    return .loading
                case .idle:
                    return .idle
                }
            }
            return .loading
        }
        
        // Create new query state
        let state = QueryState()
        activeQueries[queryKey] = state
        
        // Execute query with retry logic
        var lastError: Error?
        var attempts = 0
        let maxAttempts = options.retry ? options.retryCount : 1
        
        while attempts < maxAttempts {
            do {
                let data = try await queryFn()
                
                // Cache the result
                let entry = QueryCacheEntry<T>(
                    data: data,
                    staleTime: options.staleTime,
                    cacheTime: options.cacheTime
                )
                await cache.set(entry, forKey: queryKey)
                
                // Complete the query
                let result: QueryResult<T> = .success(data)
                state.complete(result)
                activeQueries.removeValue(forKey: queryKey)
                
                return result
            } catch {
                lastError = error
                attempts += 1
                
                if attempts < maxAttempts && options.retry {
                    // Wait before retrying
                    try? await Task.sleep(nanoseconds: UInt64(options.retryDelay * 1_000_000_000))
                }
            }
        }
        
        // All retries failed
        let error = lastError ?? QueryError.unknown
        let result: QueryResult<T> = .error(error)
        state.complete(result)
        activeQueries.removeValue(forKey: queryKey)
        
        return result
    }
    
    /// Refetch a query
    func refetch<T: Codable>(
        queryKey: String,
        queryFn: @escaping () async throws -> T,
        options: QueryOptions = .default
    ) async {
        // Invalidate cache
        await cache.invalidate(forKey: queryKey)
        
        // Execute query
        _ = await execute(queryKey: queryKey, queryFn: queryFn, options: options)
    }
    
    /// Invalidate a query (mark as stale)
    func invalidate(queryKey: String) async {
        await cache.invalidate(forKey: queryKey)
    }
    
    /// Invalidate all queries matching a prefix
    func invalidateMatching(prefix: String) async {
        // This would require tracking keys, simplified for now
        await cache.invalidate(forKey: prefix)
    }
    
    private func setupAppStateObservers() {
        NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    await self?.handleAppForeground()
                }
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: NSNotification.Name("NetworkReachabilityChanged"))
            .sink { [weak self] _ in
                Task { @MainActor in
                    await self?.handleNetworkReconnect()
                }
            }
            .store(in: &cancellables)
    }
    
    private func handleAppForeground() async {
        // Refetch stale queries on app foreground
        // This is a simplified version - in practice, you'd track which queries
        // have refetchOnWindowFocus enabled
    }
    
    private func handleNetworkReconnect() async {
        // Refetch queries on network reconnect
        // This is a simplified version - in practice, you'd track which queries
        // have refetchOnReconnect enabled
    }
}

/// Internal state tracker for active queries
private class QueryState {
    private var result: QueryResult<Any>?
    private var continuation: CheckedContinuation<QueryResult<Any>, Never>?
    
    func waitForResult() async -> QueryResult<Any>? {
        if let result = result {
            return result
        }
        
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }
    
    func complete<T>(_ result: QueryResult<T>) {
        // Convert QueryResult<T> to QueryResult<Any>
        let anyResult: QueryResult<Any> = {
            switch result {
            case .idle:
                return .idle
            case .loading:
                return .loading
            case .success(let data):
                return .success(data)
            case .error(let error):
                return .error(error)
            }
        }()
        
        self.result = anyResult
        continuation?.resume(returning: anyResult)
        continuation = nil
    }
}

/// Query errors
enum QueryError: LocalizedError {
    case unknown
    case networkError
    case cacheError
    
    var errorDescription: String? {
        switch self {
        case .unknown:
            return "An unknown error occurred"
        case .networkError:
            return "Network error occurred"
        case .cacheError:
            return "Cache error occurred"
        }
    }
}

