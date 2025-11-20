import Foundation

// MARK: - Response Wrappers
struct SupabaseResponse<T: Codable>: Codable {
    let data: T?
    let error: SupabaseError?
}

struct SupabaseError: Codable {
    let message: String
    let code: String?
    let details: String?
    
    enum CodingKeys: String, CodingKey {
        case message
        case code
        case details
    }
}

struct RPCResponse<T: Codable>: Codable {
    let success: Bool
    let data: T?
    let error: String?
}

// Helper for parsing RPC responses
extension RPCResponse {
    static func parse<T: Codable>(from data: Data) throws -> T {
        let decoder = JSONDecoder()
        return try decoder.decode(T.self, from: data)
    }
}

