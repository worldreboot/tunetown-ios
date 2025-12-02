import Foundation

struct UserProfile: Codable, Identifiable {
    let id: String
    let username: String?
    let fullName: String?
    let bio: String?
    let avatarUrl: String?
    let inGameCurrency: Double
    let auxRating: Int
    let auxStars: Int
    let website: String?
    let subscriptionTier: String?
    let auxRank: String?
    let auxRankTier: Int?
    let lastfmUsername: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case username
        case fullName = "full_name"
        case bio
        case avatarUrl = "avatar_url"
        case inGameCurrency = "in_game_currency"
        case auxRating = "aux_rating"
        case auxStars = "aux_stars"
        case website
        case subscriptionTier = "subscription_tier"
        case auxRank = "aux_rank"
        case auxRankTier = "aux_rank_tier"
        case lastfmUsername = "lastfm_username"
    }
}

