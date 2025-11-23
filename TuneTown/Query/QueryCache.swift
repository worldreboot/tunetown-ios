import Foundation

/// Protocol for type-erased cache entries
protocol CacheEntryProtocol {
    var timestamp: Date { get }
    var staleTime: TimeInterval { get }
    var cacheTime: TimeInterval { get }
    var isStale: Bool { get }
    var isExpired: Bool { get }
    func getData<T>() -> T?
}

/// Internal cache entry for query data
class QueryCacheEntry<T>: CacheEntryProtocol {
    let data: T
    let timestamp: Date
    let staleTime: TimeInterval
    let cacheTime: TimeInterval
    
    init(data: T, staleTime: TimeInterval, cacheTime: TimeInterval) {
        self.data = data
        self.timestamp = Date()
        self.staleTime = staleTime
        self.cacheTime = cacheTime
    }
    
    var isStale: Bool {
        Date().timeIntervalSince(timestamp) > staleTime
    }
    
    var isExpired: Bool {
        Date().timeIntervalSince(timestamp) > cacheTime
    }
    
    func getData<U>() -> U? {
        return data as? U
    }
}

/// Thread-safe cache for query results
@MainActor
class QueryCache {
    static let shared = QueryCache()
    
    private var cache: [String: CacheEntryProtocol] = [:]
    private let cacheQueue = DispatchQueue(label: "com.tunetown.querycache", attributes: .concurrent)
    
    private init() {
        // Start periodic cleanup
        startCleanupTimer()
    }
    
    func get(forKey key: String) async -> CacheEntryProtocol? {
        return await withCheckedContinuation { continuation in
            cacheQueue.async { [weak self] in
                guard let self = self,
                      let entry = self.cache[key] else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: entry)
            }
        }
    }
    
    func set<T>(_ entry: QueryCacheEntry<T>, forKey key: String) async {
        await withCheckedContinuation { continuation in
            cacheQueue.async(flags: .barrier) { [weak self] in
                self?.cache[key] = entry
                continuation.resume()
            }
        }
    }
    
    func remove(forKey key: String) async {
        await withCheckedContinuation { continuation in
            cacheQueue.async(flags: .barrier) { [weak self] in
                self?.cache.removeValue(forKey: key)
                continuation.resume()
            }
        }
    }
    
    func invalidate(forKey key: String) async {
        await remove(forKey: key)
    }
    
    func clear() async {
        await withCheckedContinuation { continuation in
            cacheQueue.async(flags: .barrier) { [weak self] in
                self?.cache.removeAll()
                continuation.resume()
            }
        }
    }
    
    private func startCleanupTimer() {
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.cleanupExpiredEntries()
            }
        }
    }
    
    private func cleanupExpiredEntries() async {
        await withCheckedContinuation { continuation in
            cacheQueue.async(flags: .barrier) { [weak self] in
                guard let self = self else {
                    continuation.resume()
                    return
                }
                
                var keysToRemove: [String] = []
                
                for (key, entry) in self.cache {
                    if entry.isExpired {
                        keysToRemove.append(key)
                    }
                }
                
                for key in keysToRemove {
                    self.cache.removeValue(forKey: key)
                }
                
                continuation.resume()
            }
        }
    }
}

