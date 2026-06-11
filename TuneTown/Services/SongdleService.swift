import Foundation

final class SongdleService {
    static let shared = SongdleService()
    private let baseURL = SupabaseManager.url.appendingPathComponent("functions/v1")
    
    private init() {}
    
    struct SearchBody: Encodable {
        let query: String
    }
    
    struct GuessBody: Encodable {
        let trackId: String
    }
    
    func start() async throws -> SongdleGameResponse {
        try await call("songdle-start", body: EmptyBody())
    }
    
    func search(query: String) async throws -> [SongdleTrack] {
        let response: SongdleSearchResponse = try await call(
            "songdle-search",
            body: SearchBody(query: query)
        )
        return response.results
    }
    
    func guess(trackId: String) async throws -> SongdleGameResponse {
        try await call("songdle-guess", body: GuessBody(trackId: trackId))
    }
    
    private func call<T: Decodable, Body: Encodable>(_ name: String, body: Body) async throws -> T {
        let url = baseURL.appendingPathComponent(name)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let session = try await SupabaseManager.client.auth.session
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        request.httpBody = try encoder.encode(body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SongdleServiceError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw SongdleServiceError.httpError(status: httpResponse.statusCode, data: data)
        }
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }
}

private struct EmptyBody: Encodable {}

enum SongdleServiceError: Error {
    case invalidResponse
    case httpError(status: Int, data: Data)
}
