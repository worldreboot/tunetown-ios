import Foundation

// MARK: - Artist Search Service
class ArtistSearchService {
    static let shared = ArtistSearchService()
    
    private init() {}

    private struct SearchRequest: Codable {
        let query: String
    }

    private struct SearchResponse: Codable {
        let artists: [SearchArtist]
    }

    private struct SearchArtist: Codable {
        let id: Int
        let artistName: String
        let artistSpotifyId: String
        let provider: String?
        let providerArtistId: String?
        let canonicalArtistId: String?
        let mappingStatus: String?
        let price: Int
        let dropCount: Int
        let imageUrl: String?
    }
    
    /// `allowSignedOut` lets the onboarding tutorial search before the player has an account.
    func searchArtists(query: String, allowSignedOut: Bool = false) async throws -> [ArtistCrate] {
        guard query.count >= 2 else {
            return []
        }

        let response: SearchResponse = try await EdgeFunctionClient.call(
            "crate-search-artists",
            body: SearchRequest(query: query),
            allowSignedOut: allowSignedOut
        )
        return response.artists.map { artist in
            ArtistCrate(
                id: artist.id,
                artistName: artist.artistName,
                artistSpotifyId: artist.artistSpotifyId,
                provider: artist.provider,
                providerArtistId: artist.providerArtistId,
                canonicalArtistId: artist.canonicalArtistId,
                mappingStatus: artist.mappingStatus,
                price: artist.price,
                dropCount: artist.dropCount,
                imageUrl: artist.imageUrl
            )
        }
    }
}
