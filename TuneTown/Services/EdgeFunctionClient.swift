import Foundation

/// Client for calling Supabase Edge Functions.
struct EdgeFunctionClient {
    static let baseURL = SupabaseManager.url.appendingPathComponent("functions/v1")
    
    /// Gets the current access token from Supabase auth session
    static func getAccessToken() async throws -> String {
        let session = try await SupabaseManager.client.auth.session
        return session.accessToken
    }
    
    /// Logs the current access token to console (useful for stress testing)
    /// Call this from Settings or debug menu to get your auth token
    static func logAccessToken() async {
        #if DEBUG
        do {
            let token = try await getAccessToken()
            print("🔑 [EdgeFunctionClient] Current Auth Token:")
            print("   \(token)")
            print("   Use this token for stress testing: export TEST_AUTH_TOKEN='\(token)'")
        } catch {
            print("❌ [EdgeFunctionClient] Failed to get access token: \(error)")
        }
        #endif
    }
    
    /// Generic call helper for JSON edge functions
    /// - Parameters:
    ///   - name: The edge function name (e.g., "get-challenge")
    ///   - body: Optional request body (must be Encodable)
    ///   - headers: Optional additional headers
    ///   - allowSignedOut: Send the app's public key when nobody is signed in, for the few
    ///     functions that don't need a player (the onboarding tutorial's artist search)
    /// - Returns: Decoded response of type T
    static func call<T: Decodable, Body: Encodable>(
        _ name: String,
        body: Body? = nil,
        headers: [String: String] = [:],
        allowSignedOut: Bool = false
    ) async throws -> T {
        var url = baseURL
        url.appendPathComponent(name)
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization token
        let token: String
        if allowSignedOut {
            token = (try? await getAccessToken()) ?? SupabaseManager.anonKey
        } else {
            token = try await getAccessToken()
        }
        request.setValue(SupabaseManager.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        // Add any additional headers
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        
        // Add body if provided
        if let body = body {
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            let data = try encoder.encode(body)
            request.httpBody = data
        }
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw EdgeFunctionError.invalidResponse
        }
        
        guard (200..<300).contains(httpResponse.statusCode) else {
            // Try to decode error response if available
            if let errorString = String(data: data, encoding: .utf8) {
                print("❌ [EdgeFunctionClient] HTTP error \(httpResponse.statusCode): \(errorString)")
            }
            throw EdgeFunctionError.httpError(status: httpResponse.statusCode, data: data)
        }
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }
    
    /// Call edge function that returns Void (no response body)
    /// - Parameters:
    ///   - name: The edge function name
    ///   - body: Optional request body
    ///   - headers: Optional additional headers
    static func callVoid<Body: Encodable>(
        _ name: String,
        body: Body? = nil,
        headers: [String: String] = [:]
    ) async throws {
        var url = baseURL
        url.appendPathComponent(name)
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization token
        let token = try await getAccessToken()
        request.setValue(SupabaseManager.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        // Add any additional headers
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        
        // Add body if provided
        if let body = body {
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            let data = try encoder.encode(body)
            request.httpBody = data
        }
        
        let (_, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw EdgeFunctionError.invalidResponse
        }
        
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw EdgeFunctionError.httpError(status: httpResponse.statusCode, data: Data())
        }
    }
    
    /// Call edge function with custom body data (for cases like App Attestation where we need exact bytes)
    /// - Parameters:
    ///   - name: The edge function name
    ///   - bodyData: Raw body data to send
    ///   - headers: Additional headers (Authorization is added automatically)
    /// - Returns: Decoded response of type T
    static func callWithRawBody<T: Decodable>(
        _ name: String,
        bodyData: Data,
        headers: [String: String] = [:]
    ) async throws -> T {
        var url = baseURL
        url.appendPathComponent(name)
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization token
        let token = try await getAccessToken()
        request.setValue(SupabaseManager.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        // Add any additional headers
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        
        request.httpBody = bodyData
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw EdgeFunctionError.invalidResponse
        }
        
        guard (200..<300).contains(httpResponse.statusCode) else {
            // Try to decode error response if available
            if let errorString = String(data: data, encoding: .utf8) {
                print("❌ [EdgeFunctionClient] HTTP error \(httpResponse.statusCode): \(errorString)")
            }
            throw EdgeFunctionError.httpError(status: httpResponse.statusCode, data: data)
        }
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }
}

enum EdgeFunctionError: Error {
    case invalidResponse
    case httpError(status: Int, data: Data)
}
