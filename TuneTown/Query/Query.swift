import Foundation
import SwiftUI
import Combine

/// Property wrapper for automatic data fetching with caching and refetching
@propertyWrapper
@MainActor
public struct Query<T: Codable>: DynamicProperty {
    @StateObject private var queryState: QueryStateObject<T>
    
    private let queryKey: String
    private let queryFn: () async throws -> T
    private let options: QueryOptions
    
    public init(
        queryKey: String,
        queryFn: @escaping () async throws -> T,
        options: QueryOptions = .default
    ) {
        self.queryKey = queryKey
        self.queryFn = queryFn
        self.options = options
        self._queryState = StateObject(wrappedValue: QueryStateObject(queryKey: queryKey, queryFn: queryFn, options: options))
    }
    
    public var wrappedValue: QueryResult<T> {
        queryState.result
    }
    
    public var projectedValue: QueryBinding<T> {
        QueryBinding(queryState: queryState)
    }
    
    public func refetch() async {
        await queryState.refetch()
    }
    
    public func invalidate() async {
        await queryState.invalidate()
    }
}

/// Binding-like interface for query operations
@MainActor
public struct QueryBinding<T: Codable> {
    let queryState: QueryStateObject<T>
    
    public var result: QueryResult<T> {
        queryState.result
    }
    
    public func refetch() async {
        await queryState.refetch()
    }
    
    public func invalidate() async {
        await queryState.invalidate()
    }
}

/// Observable object that manages query state
@MainActor
class QueryStateObject<T: Codable>: ObservableObject {
    @Published var result: QueryResult<T> = .idle
    
    private let queryKey: String
    private let queryFn: () async throws -> T
    private let options: QueryOptions
    private let manager = QueryManager.shared
    
    init(queryKey: String, queryFn: @escaping () async throws -> T, options: QueryOptions) {
        self.queryKey = queryKey
        self.queryFn = queryFn
        self.options = options
        
        Task {
            await load()
        }
    }
    
    func load() async {
        result = .loading
        let newResult = await manager.execute(queryKey: queryKey, queryFn: queryFn, options: options)
        result = newResult
    }
    
    func refetch() async {
        await manager.refetch(queryKey: queryKey, queryFn: queryFn, options: options)
        await load()
    }
    
    func invalidate() async {
        await manager.invalidate(queryKey: queryKey)
        await load()
    }
}

