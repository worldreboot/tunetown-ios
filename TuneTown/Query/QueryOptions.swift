import Foundation

/// Configuration options for a query
public struct QueryOptions {
    /// Time in seconds before data is considered stale (default: 60)
    public let staleTime: TimeInterval
    
    /// Time in seconds before cached data is garbage collected (default: 300)
    public let cacheTime: TimeInterval
    
    /// Whether to refetch on window focus (app becomes active)
    public let refetchOnWindowFocus: Bool
    
    /// Whether to refetch on reconnect
    public let refetchOnReconnect: Bool
    
    /// Whether to keep previous data while refetching
    public let keepPreviousData: Bool
    
    /// Whether to retry on error
    public let retry: Bool
    
    /// Maximum number of retry attempts
    public let retryCount: Int
    
    /// Delay between retries in seconds
    public let retryDelay: TimeInterval
    
    public init(
        staleTime: TimeInterval = 60,
        cacheTime: TimeInterval = 300,
        refetchOnWindowFocus: Bool = true,
        refetchOnReconnect: Bool = true,
        keepPreviousData: Bool = true,
        retry: Bool = true,
        retryCount: Int = 3,
        retryDelay: TimeInterval = 1.0
    ) {
        self.staleTime = staleTime
        self.cacheTime = cacheTime
        self.refetchOnWindowFocus = refetchOnWindowFocus
        self.refetchOnReconnect = refetchOnReconnect
        self.keepPreviousData = keepPreviousData
        self.retry = retry
        self.retryCount = retryCount
        self.retryDelay = retryDelay
    }
    
    public static let `default` = QueryOptions()
    
    /// Options for queries that should never be cached
    public static let noCache = QueryOptions(
        staleTime: 0,
        cacheTime: 0,
        refetchOnWindowFocus: false,
        refetchOnReconnect: false
    )
    
    /// Options for queries that should always be fresh
    public static let alwaysFresh = QueryOptions(
        staleTime: 0,
        cacheTime: 60,
        refetchOnWindowFocus: true,
        refetchOnReconnect: true
    )
}

