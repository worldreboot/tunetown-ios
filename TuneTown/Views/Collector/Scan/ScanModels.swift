import Foundation

// "In the Wild" scanning: what the scan-* edge functions send back, and the calls to them.
// Responses decode through EdgeFunctionClient (snake_case keys become camelCase), so the models
// carry no CodingKeys.

/// How far the player is toward crafting one song: its Audio Fragments and what it upgrades to.
struct ScanSongProgress: Decodable, Identifiable, Hashable {
    let trackId: String
    let title: String
    let artistName: String
    let coverUrl: String?
    /// The song's real rarity, which its Bootleg becomes when upgraded.
    let rarity: String
    let fragments: Int
    let fragmentsToCraft: Int
    let craftable: Bool

    var id: String { trackId }
}

/// A crafted Bootleg card still waiting for its upgrade.
struct ScanBootleg: Decodable, Identifiable, Hashable {
    let userDropId: Int
    let trackId: String
    let title: String?
    let artistName: String?
    let coverUrl: String?
    let craftNumber: Int?
    let upgradeRarity: String
    let tradeStatus: String?

    var id: Int { userDropId }
    /// Cards listed on the market or in a trade offer can't be upgraded until they come back.
    var isTradable: Bool { (tradeStatus ?? "available") == "available" }
}

struct ScanCollectionResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let scansPerDay: Int?
    let scansUsed: Int?
    let scansLeft: Int?
    let fragmentsToCraft: Int?
    let upgradeCost: Int?
    let finds: [ScanSongProgress]?
    let bootlegs: [ScanBootleg]?
}

struct ScanSubmitResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    /// False when we have no card for the song yet (the scan still counts).
    let known: Bool?
    let fragmentGranted: Bool?
    let alreadyFoundToday: Bool?
    let song: ScanSongProgress?
    let scansPerDay: Int?
    let scansUsed: Int?
    let scansLeft: Int?
}

struct ScanCraftResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let card: GrantedCard?
    let song: ScanSongProgress?
}

struct ScanUpgradeResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let userDropId: Int?
    let trackId: String?
    let rarity: String?
    let charged: Bool?
    let balance: Double?
}

/// What Shazam recognised, as sent to scan-submit.
struct RecognizedSong: Equatable {
    let isrc: String?
    let shazamId: String?
    let title: String?
    let artist: String?
    let artworkURL: URL?
}

enum ScanService {
    private struct Empty: Encodable {}

    private struct SubmitRequest: Encodable {
        let isrc: String?
        let shazamId: String?
        let title: String?
        let artist: String?
    }

    private struct CraftRequest: Encodable {
        let trackId: String
    }

    private struct UpgradeRequest: Encodable {
        let userDropId: Int
    }

    static func collection() async throws -> ScanCollectionResponse {
        let response: ScanCollectionResponse = try await EdgeFunctionClient.call("scan-collection", body: Empty())
        return try response.orThrow()
    }

    static func submit(_ song: RecognizedSong) async throws -> ScanSubmitResponse {
        let response: ScanSubmitResponse = try await EdgeFunctionClient.call(
            "scan-submit",
            body: SubmitRequest(isrc: song.isrc, shazamId: song.shazamId, title: song.title, artist: song.artist)
        )
        return try response.orThrow()
    }

    static func craft(trackId: String) async throws -> ScanCraftResponse {
        let response: ScanCraftResponse = try await EdgeFunctionClient.call(
            "scan-craft",
            body: CraftRequest(trackId: trackId)
        )
        return try response.orThrow()
    }

    static func upgrade(userDropId: Int) async throws -> ScanUpgradeResponse {
        let response: ScanUpgradeResponse = try await EdgeFunctionClient.call(
            "scan-upgrade",
            body: UpgradeRequest(userDropId: userDropId)
        )
        return try response.orThrow()
    }
}
