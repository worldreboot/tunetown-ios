import Foundation
import SwiftUI

/// Represents the state of a query operation
@MainActor
public enum QueryResult<T> {
    case idle
    case loading
    case success(T)
    case error(Error)
    
    /// The data if available
    public var data: T? {
        if case .success(let value) = self {
            return value
        }
        return nil
    }
    
    /// The error if available
    public var error: Error? {
        if case .error(let error) = self {
            return error
        }
        return nil
    }
    
    /// Whether the query is currently loading
    public var isLoading: Bool {
        if case .loading = self {
            return true
        }
        return false
    }
    
    /// Whether the query has data
    public var hasData: Bool {
        data != nil
    }
    
    /// Whether the query has an error
    public var hasError: Bool {
        error != nil
    }
}

