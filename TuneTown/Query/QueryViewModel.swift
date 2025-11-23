import Foundation
import SwiftUI
import Combine

/// Helper extension for ViewModels to use Query pattern
@MainActor
extension ObservableObject {
    /// Execute a query and update published properties
    func executeQuery<T: Codable>(
        queryKey: String,
        queryFn: @escaping () async throws -> T,
        options: QueryOptions = .default,
        onSuccess: @escaping (T) -> Void,
        onError: ((Error) -> Void)? = nil
    ) async {
        let result = await QueryManager.shared.execute(
            queryKey: queryKey,
            queryFn: queryFn,
            options: options
        )
        
        switch result {
        case .success(let data):
            onSuccess(data)
        case .error(let error):
            onError?(error)
        case .loading, .idle:
            break
        }
    }
    
    /// Refetch a query
    func refetchQuery<T: Codable>(
        queryKey: String,
        queryFn: @escaping () async throws -> T,
        options: QueryOptions = .default
    ) async {
        await QueryManager.shared.refetch(
            queryKey: queryKey,
            queryFn: queryFn,
            options: options
        )
    }
    
    /// Invalidate a query
    func invalidateQuery(queryKey: String) async {
        await QueryManager.shared.invalidate(queryKey: queryKey)
    }
}

