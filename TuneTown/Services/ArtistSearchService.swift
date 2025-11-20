import Foundation

// MARK: - Artist Search Service
class ArtistSearchService {
    static let shared = ArtistSearchService()
    
    private init() {}
    
    func searchArtists(query: String) async throws -> [ArtistCrate] {
        guard query.count >= 2 else {
            return []
        }
        
        guard let url = URL(string: "https://api.deezer.com/search/artist?q=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") else {
            throw NSError(domain: "ArtistSearchService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid URL"])
        }
        
        let (data, _) = try await URLSession.shared.data(from: url)
        let response = try JSONDecoder().decode(DeezerArtistSearchResponse.self, from: data)
        
        guard let artists = response.data else {
            return []
        }
        
        return artists.map { artist in
            ArtistCrate(
                id: artist.id,
                artistName: artist.name,
                artistSpotifyId: "\(artist.id)", // Deezer ID, will need mapping
                price: 100, // Default price
                dropCount: 10,
                imageUrl: artist.pictureMedium ?? artist.pictureBig ?? artist.pictureSmall
            )
        }
    }
}

