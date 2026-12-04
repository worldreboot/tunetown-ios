import Foundation

/// Calls to the crate-digging edge functions. The server keeps the sleeves hidden until the pull,
/// decides what peeks and tokens cost, and charges coins; the app only shows what it's told.
enum CrateDigService {
    private struct Empty: Encodable {}

    private struct StartRequest: Encodable {
        let bucket: String
        let abandonOpen: Bool
    }

    private struct PeekRequest: Encodable {
        let sessionId: Int
        let index: Int
        let attribute: String
    }

    private struct PullRequest: Encodable {
        let sessionId: Int
        let index: Int
        let maxCost: Double
    }

    static func crates() async throws -> DigCratesResponse {
        let response: DigCratesResponse = try await EdgeFunctionClient.call("dig-crates", body: Empty())
        return try response.orThrow()
    }

    static func start(bucket: String, abandonOpen: Bool) async throws -> DigStartResponse {
        let response: DigStartResponse = try await EdgeFunctionClient.call(
            "dig-start",
            body: StartRequest(bucket: bucket, abandonOpen: abandonOpen)
        )
        return try response.orThrow()
    }

    static func peek(sessionId: Int, index: Int, attribute: DigAttribute) async throws -> DigPeekResponse {
        let response: DigPeekResponse = try await EdgeFunctionClient.call(
            "dig-peek",
            body: PeekRequest(sessionId: sessionId, index: index, attribute: attribute.rawValue)
        )
        return try response.orThrow()
    }

    /// `maxCost` is the price the player saw on the Pull button; the server refuses to charge more.
    static func pull(sessionId: Int, index: Int, maxCost: Double) async throws -> DigPullResponse {
        let response: DigPullResponse = try await EdgeFunctionClient.call(
            "dig-pull",
            body: PullRequest(sessionId: sessionId, index: index, maxCost: maxCost)
        )
        return try response.orThrow()
    }
}
