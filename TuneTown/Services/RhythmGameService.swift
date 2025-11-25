import Foundation
import Supabase

// MARK: - Rhythm Game Service
class RhythmGameService {
    static let shared = RhythmGameService()
    
    private init() {}
    
    struct BeatChartResponse: Codable {
        let dropId: Int
        let trackId: String
        let trackTitle: String?
        let artistName: String?
        let albumTitle: String?
        let imageUrl: String?
        let previewUrl: String?
        let colors: Colors?
        let duration: Double?
        let beats: Beats
        let notes: [Note]?
        
        struct Colors: Codable {
            let background: String?
            let border: String?
        }
        
        struct Beats: Codable {
            let times: [Double]
            let count: Int
            let tempo: Double?
            let version: String
            let source: String
            let refreshedAt: String
            let wasRefreshed: Bool
            let isProcessing: Bool?
        }
        
        struct Note: Codable {
            let time: Double
            let lane: Int
            let type: String
            let dir: String?
            let duration: Double
        }
        
        enum CodingKeys: String, CodingKey {
            case dropId
            case trackId
            case trackTitle
            case artistName
            case albumTitle
            case imageUrl
            case previewUrl
            case colors
            case duration
            case beats
            case notes
        }
    }
    
    func getBeatChart(dropId: Int) async throws -> BeatChartResponse {
        print("🎵 [RhythmGameService] getBeatChart called for dropId: \(dropId)")
        
        // First, get the drop to find the track_id
        struct DropResponse: Codable {
            let spotifyTrackId: String?
            let trackName: String?
            let artistName: String?
            let imageUrl: String?
            
            enum CodingKeys: String, CodingKey {
                case spotifyTrackId = "spotify_track_id"
                case trackName = "track_name"
                case artistName = "artist_name"
                case imageUrl = "image_url"
            }
        }
        
        print("🎵 [RhythmGameService] Querying user_drops for dropId: \(dropId)")
        let drop: DropResponse = try await SupabaseManager.client
            .from("user_drops")
            .select("spotify_track_id, track_name, artist_name, image_url")
            .eq("id", value: dropId)
            .single()
            .execute()
            .value
        
        print("🎵 [RhythmGameService] Drop query result - trackId: \(drop.spotifyTrackId ?? "nil"), trackName: \(drop.trackName ?? "nil")")
        
        guard let trackId = drop.spotifyTrackId else {
            print("❌ [RhythmGameService] Drop has no track_id!")
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Drop has no track_id"])
        }
        
        print("🎵 [RhythmGameService] Using trackId: \(trackId)")
        
        // Query track_rhythm_data directly
        struct RhythmDataResponse: Codable {
            let trackId: String
            let beatTimes: [Double]
            let tempo: Double?
            let beatVersion: String
            let source: String
            let beatCount: Int?
            let notes: [BeatChartResponse.Note]?
            let lastFetchedAt: String
            let processingStatus: String?
            
            enum CodingKeys: String, CodingKey {
                case trackId = "track_id"
                case beatTimes = "beat_times"
                case tempo
                case beatVersion = "beat_version"
                case source
                case beatCount = "beat_count"
                case notes
                case lastFetchedAt = "last_fetched_at"
                case processingStatus = "processing_status"
            }
        }
        
        print("🎵 [RhythmGameService] Querying track_rhythm_data for trackId: \(trackId)")
        let rhythmData: RhythmDataResponse = try await SupabaseManager.client
            .from("track_rhythm_data")
            .select("track_id, beat_times, tempo, beat_version, source, beat_count, notes, last_fetched_at, processing_status")
            .eq("track_id", value: trackId)
            .single()
            .execute()
            .value
        
        print("🎵 [RhythmGameService] Rhythm data found - beatCount: \(rhythmData.beatCount ?? 0), notesCount: \(rhythmData.notes?.count ?? 0), processingStatus: \(rhythmData.processingStatus ?? "nil")")
        
        // Check if still processing
        if rhythmData.processingStatus == "processing" {
            print("⚠️ [RhythmGameService] Chart is still processing!")
            throw NSError(domain: "RhythmGameService", code: -2, userInfo: [NSLocalizedDescriptionKey: "Beat chart is still being generated. Please try again in a moment."])
        }
        
        // Get track metadata from deezer_artist_tracks
        struct TrackMetadata: Codable {
            let title: String?
            let albumTitle: String?
            let previewUrl: String?
            let coverUrl: String?
            let backgroundColor: String?
            let borderColor: String?
            let duration: Double?
            
            enum CodingKeys: String, CodingKey {
                case title
                case albumTitle = "album_title"
                case previewUrl = "preview_url"
                case coverUrl = "cover_url"
                case backgroundColor = "background_color"
                case borderColor = "border_color"
                case duration
            }
        }
        
        print("🎵 [RhythmGameService] Querying deezer_artist_tracks for trackId: \(trackId)")
        let trackMetadata: TrackMetadata? = try? await SupabaseManager.client
            .from("deezer_artist_tracks")
            .select("title, album_title, preview_url, cover_url, background_color, border_color, duration")
            .eq("track_id", value: trackId)
            .single()
            .execute()
            .value
        
        print("🎵 [RhythmGameService] Track metadata - title: \(trackMetadata?.title ?? "nil"), duration: \(trackMetadata?.duration ?? 0)")
        
        // Build the response
        print("🎵 [RhythmGameService] Building BeatChartResponse...")
        let beats = BeatChartResponse.Beats(
            times: rhythmData.beatTimes,
            count: rhythmData.beatCount ?? rhythmData.beatTimes.count,
            tempo: rhythmData.tempo,
            version: rhythmData.beatVersion,
            source: rhythmData.source,
            refreshedAt: rhythmData.lastFetchedAt,
            wasRefreshed: false,
            isProcessing: rhythmData.processingStatus == "processing"
        )
        
        let colors = BeatChartResponse.Colors(
            background: trackMetadata?.backgroundColor,
            border: trackMetadata?.borderColor
        )
        
        let response = BeatChartResponse(
            dropId: dropId,
            trackId: trackId,
            trackTitle: trackMetadata?.title ?? drop.trackName,
            artistName: drop.artistName,
            albumTitle: trackMetadata?.albumTitle,
            imageUrl: trackMetadata?.coverUrl ?? drop.imageUrl,
            previewUrl: trackMetadata?.previewUrl,
            colors: colors,
            duration: trackMetadata?.duration,
            beats: beats,
            notes: rhythmData.notes
        )
        
        print("✅ [RhythmGameService] BeatChartResponse created successfully - beats: \(response.beats.times.count), notes: \(response.notes?.count ?? 0)")
        return response
    }
    
    // MARK: - Leaderboard
    
    struct LeaderboardEntry: Codable, Identifiable {
        let rank: Int64
        let userId: UUID
        let username: String
        let avatarUrl: String?
        let accuracy: Double
        let score: Int
        let maxCombo: Int
        let perfectCount: Int
        let greatCount: Int
        let goodCount: Int
        let missCount: Int
        let createdAt: String
        
        var id: UUID { userId }
        
        enum CodingKeys: String, CodingKey {
            case rank
            case userId = "user_id"
            case username
            case avatarUrl = "avatar_url"
            case accuracy
            case score
            case maxCombo = "max_combo"
            case perfectCount = "perfect_count"
            case greatCount = "great_count"
            case goodCount = "good_count"
            case missCount = "miss_count"
            case createdAt = "created_at"
        }
    }
    
    func getLeaderboard(
        trackId: String,
        limit: Int = 100,
        bestPerUser: Bool = true
    ) async throws -> [LeaderboardEntry] {
        print("🏆 [RhythmGameService] getLeaderboard called for trackId: \(trackId), limit: \(limit), bestPerUser: \(bestPerUser)")
        
        // Use AnyCodable to handle mixed parameter types
        let entries: [LeaderboardEntry] = try await SupabaseManager.client
            .rpc("get_rhythm_track_leaderboard", params: [
                "p_track_id": AnyCodable(trackId),
                "p_limit": AnyCodable(limit),
                "p_best_per_user": AnyCodable(bestPerUser)
            ])
            .execute()
            .value
        
        print("✅ [RhythmGameService] Leaderboard fetched successfully - \(entries.count) entries")
        return entries
    }
    
    // MARK: - Submit Score
    
    struct SubmitRunResponse: Codable {
        let coinsAwarded: Int
        let score: Int
        let accuracy: Double
        let noteCount: Int
        let trackId: String
        let maxCombo: Int
        let newBalance: Double?
        
        enum CodingKeys: String, CodingKey {
            case coinsAwarded = "coins_awarded"
            case score
            case accuracy
            case noteCount = "note_count"
            case trackId = "track_id"
            case maxCombo = "max_combo"
            case newBalance = "new_balance"
        }
    }
    
    func submitRun(
        dropId: Int,
        perfect: Int,
        great: Int,
        good: Int,
        miss: Int,
        maxCombo: Int,
        accuracy: Float,
        durationMs: Int? = nil
    ) async throws -> SubmitRunResponse {
        let notesJudged = perfect + great + good + miss
        print("🏆 [RhythmGameService] submitRun called - dropId: \(dropId)")
        print("🏆 [RhythmGameService] Judgements - perfect: \(perfect), great: \(great), good: \(good), miss: \(miss)")
        print("🏆 [RhythmGameService] Total notes judged: \(notesJudged), maxCombo: \(maxCombo), duration: \(durationMs ?? 0)ms")
        
        var body: [String: AnyCodable] = [
            "drop_id": AnyCodable(dropId),
            "perfect": AnyCodable(perfect),
            "great": AnyCodable(great),
            "good": AnyCodable(good),
            "miss": AnyCodable(miss),
            "max_combo": AnyCodable(maxCombo),
            "accuracy": AnyCodable(Double(accuracy) / 100.0) // Convert from percentage (0-100) to decimal (0-1)
        ]
        
        if let duration = durationMs {
            body["duration_ms"] = AnyCodable(duration)
        }
        
        do {
            // functions.invoke with type annotation should decode directly
            let response: SubmitRunResponse = try await SupabaseManager.client
                .functions
                .invoke("rhythm-game-submit-run", options: FunctionInvokeOptions(body: body))
            
            print("✅ [RhythmGameService] Score submitted successfully - coinsAwarded: \(response.coinsAwarded), score: \(response.score)")
            return response
        } catch let decodingError as DecodingError {
            // Handle decoding errors - log details
            print("❌ [RhythmGameService] Decoding error: \(decodingError)")
            switch decodingError {
            case .typeMismatch(let type, let context):
                print("❌ [RhythmGameService] Type mismatch - expected: \(type), context: \(context)")
            case .valueNotFound(let type, let context):
                print("❌ [RhythmGameService] Value not found - type: \(type), context: \(context)")
            case .keyNotFound(let key, let context):
                print("❌ [RhythmGameService] Key not found - key: \(key), context: \(context)")
            case .dataCorrupted(let context):
                print("❌ [RhythmGameService] Data corrupted - context: \(context)")
            @unknown default:
                print("❌ [RhythmGameService] Unknown decoding error")
            }
            
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Failed to decode response: \(decodingError.localizedDescription)"
            ])
        } catch {
            // Other errors
            print("❌ [RhythmGameService] Error submitting score: \(error)")
            
            if let nsError = error as NSError? {
                print("❌ [RhythmGameService] Error domain: \(nsError.domain), code: \(nsError.code)")
                print("❌ [RhythmGameService] Error userInfo: \(nsError.userInfo)")
            }
            
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Score submission failed. Notes judged: \(notesJudged). Error: \(error.localizedDescription)",
                NSUnderlyingErrorKey: error
            ])
        }
    }
    
    // MARK: - Deezer API
    
    struct DeezerTrackResponse: Codable {
        let id: Int64
        let title: String
        let preview: String?
        let error: DeezerError?
        
        struct DeezerError: Codable {
            let type: String
            let message: String
            let code: Int
        }
    }
    
    /// Fetches the preview URL for a track from the Deezer API
    /// - Parameter trackId: The Deezer track ID
    /// - Returns: The preview URL string
    /// - Throws: An error if the API call fails or no preview is available
    func fetchDeezerPreviewUrl(trackId: String) async throws -> String {
        print("🎵 [RhythmGameService] fetchDeezerPreviewUrl called for trackId: \(trackId)")
        
        guard let url = URL(string: "https://api.deezer.com/track/\(trackId)") else {
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid track ID"
            ])
        }
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "Invalid response from Deezer API"
                ])
            }
            
            guard httpResponse.statusCode == 200 else {
                throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "Deezer API request failed: \(httpResponse.statusCode)"
                ])
            }
            
            let decoder = JSONDecoder()
            let trackData = try decoder.decode(DeezerTrackResponse.self, from: data)
            
            if let error = trackData.error {
                throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: error.message.isEmpty ? "Track not found on Deezer" : error.message
                ])
            }
            
            guard let previewUrl = trackData.preview, !previewUrl.isEmpty else {
                throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "No preview available for this track on Deezer"
                ])
            }
            
            print("✅ [RhythmGameService] Successfully fetched Deezer preview URL: \(previewUrl)")
            return previewUrl
        } catch let decodingError as DecodingError {
            print("❌ [RhythmGameService] Failed to decode Deezer API response: \(decodingError)")
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Failed to parse Deezer API response: \(decodingError.localizedDescription)"
            ])
        } catch {
            print("❌ [RhythmGameService] Failed to fetch Deezer preview URL: \(error)")
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Failed to fetch preview from Deezer: \(error.localizedDescription)"
            ])
        }
    }
}

