import Foundation

enum SongdleGameStatus: String, Codable {
    case playing
    case won
    case lost
}

enum SongdleCellStatus: String, Codable {
    case correct
    case partial
    case miss
    case unknown
}

enum SongdleDirection: String, Codable {
    case higher
    case lower
}

struct SongdleTrack: Codable, Identifiable, Equatable {
    let trackId: String
    let title: String
    let artistName: String
    let albumTitle: String
    let coverUrl: String?
    let releaseYear: Int?
    let durationMs: Double?
    let tempo: Double?
    let popularity: Double?
    let trackCount: Double?
    let genres: [String]?
    let primaryGenre: String?
    let label: String?
    let artistCountryCode: String?
    let artistCountryName: String?
    let artistType: String?
    let previewUrl: String?
    
    var id: String { trackId }
}

struct SongdleFeedbackText: Codable {
    let value: String?
    let status: SongdleCellStatus
}

struct SongdleFeedbackNumber: Codable {
    let value: Double?
    let status: SongdleCellStatus
    let direction: SongdleDirection?
}

struct SongdleFeedbackYear: Codable {
    let value: Int?
    let status: SongdleCellStatus
    let direction: SongdleDirection?
    let sameDecade: Bool?
}

struct SongdleFeedback: Codable {
    let artist: SongdleFeedbackText
    let genre: SongdleFeedbackText
    let country: SongdleFeedbackText?
    let artistType: SongdleFeedbackText?
    let year: SongdleFeedbackYear
    let tempo: SongdleFeedbackNumber
    let popularity: SongdleFeedbackNumber?
    let trackCount: SongdleFeedbackNumber?
    let album: SongdleFeedbackText
    let label: SongdleFeedbackText?
    let duration: SongdleFeedbackNumber
}

struct SongdleAttempt: Codable, Identifiable {
    let id: Int
    let attemptNumber: Int
    let isCorrect: Bool
    let createdAt: String
    let guess: SongdleTrack
    let feedback: SongdleFeedback
}

struct SongdleClues: Codable {
    let tempo: Double?
    let coverUrl: String?
    let initials: String?
}

struct SongdleGameResponse: Codable {
    let puzzleDate: String
    let maxAttempts: Int
    let status: SongdleGameStatus
    let attempts: [SongdleAttempt]
    let clues: SongdleClues
    let reveal: SongdleTrack?
}

struct SongdleSearchResponse: Codable {
    let results: [SongdleTrack]
}
