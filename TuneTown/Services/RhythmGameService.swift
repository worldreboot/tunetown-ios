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
        
        // First, get the ISRC for this track
        struct TrackISRC: Codable {
            let isrc: String?
            
            enum CodingKeys: String, CodingKey {
                case isrc
            }
        }
        
        print("🎵 [RhythmGameService] Fetching ISRC from spotify_artist_tracks for trackId: \(trackId)")
        let trackISRC: TrackISRC? = try? await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("isrc")
            .eq("track_id", value: trackId)
            .single()
            .execute()
            .value
        
        let isrc = trackISRC?.isrc
        print("🎵 [RhythmGameService] Track ISRC: \(isrc ?? "nil")")
        
        // Query track_rhythm_data directly by track_id first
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
        
        // Try to find rhythm data by track_id first
        print("🎵 [RhythmGameService] Querying track_rhythm_data for trackId: \(trackId)")
        var rhythmData: RhythmDataResponse? = try? await SupabaseManager.client
            .from("track_rhythm_data")
            .select("track_id, beat_times, tempo, beat_version, source, beat_count, notes, last_fetched_at, processing_status")
            .eq("track_id", value: trackId)
            .single()
            .execute()
            .value
        
        // If not found and we have an ISRC, try to find rhythm data by ISRC
        if rhythmData == nil, let isrc = isrc, !isrc.isEmpty {
            print("⚠️ [RhythmGameService] No rhythm data found for trackId \(trackId), trying to find by ISRC: \(isrc)")
            
            // Get all tracks with this ISRC, then check each for rhythm data
            struct TrackRow: Codable {
                let trackId: String
                
                enum CodingKeys: String, CodingKey {
                    case trackId = "track_id"
                }
            }
            
            if let tracksWithIsrc: [TrackRow] = try? await SupabaseManager.client
                .from("spotify_artist_tracks")
                .select("track_id")
                .eq("isrc", value: isrc)
                .execute()
                .value {
                
                print("🎵 [RhythmGameService] Found \(tracksWithIsrc.count) track(s) with ISRC \(isrc), checking for rhythm data...")
                
                // Try each track_id until we find one with rhythm data
                for trackRow in tracksWithIsrc {
                    if let foundRhythmData: RhythmDataResponse = try? await SupabaseManager.client
                        .from("track_rhythm_data")
                        .select("track_id, beat_times, tempo, beat_version, source, beat_count, notes, last_fetched_at, processing_status")
                        .eq("track_id", value: trackRow.trackId)
                        .single()
                        .execute()
                        .value {
                        print("✅ [RhythmGameService] Found rhythm data by ISRC! track_id: \(foundRhythmData.trackId)")
                        rhythmData = foundRhythmData
                        break
                    }
                }
            }
        }
        
        guard let rhythmData = rhythmData else {
            print("❌ [RhythmGameService] No rhythm data found for trackId: \(trackId)\(isrc != nil ? " (ISRC: \(isrc!))" : "")")
            throw NSError(domain: "RhythmGameService", code: -3, userInfo: [NSLocalizedDescriptionKey: "No rhythm data available for this track. The beat chart may still be generating."])
        }
        
        print("🎵 [RhythmGameService] Rhythm data found - beatCount: \(rhythmData.beatCount ?? 0), notesCount: \(rhythmData.notes?.count ?? 0), processingStatus: \(rhythmData.processingStatus ?? "nil")")
        
        // Check if still processing
        if rhythmData.processingStatus == "processing" {
            print("⚠️ [RhythmGameService] Chart is still processing!")
            throw NSError(domain: "RhythmGameService", code: -2, userInfo: [NSLocalizedDescriptionKey: "Beat chart is still being generated. Please try again in a moment."])
        }
        
        // Get track metadata from spotify_artist_tracks (use original trackId from drop)
        struct TrackMetadataRaw: Codable {
            let title: String?
            let albumTitle: String?
            let previewUrl: String?
            let coverUrl: String?
            let backgroundColor: String?
            let borderColor: String?
            let durationMs: Double?
            
            enum CodingKeys: String, CodingKey {
                case title
                case albumTitle = "album_title"
                case previewUrl = "preview_url"
                case coverUrl = "cover_url"
                case backgroundColor = "background_color"
                case borderColor = "border_color"
                case durationMs = "duration_ms"
            }
        }
        
        struct TrackMetadata: Codable {
            let title: String?
            let albumTitle: String?
            let previewUrl: String?
            let coverUrl: String?
            let backgroundColor: String?
            let borderColor: String?
            let duration: Double?
        }
        
        print("🎵 [RhythmGameService] Querying spotify_artist_tracks for trackId: \(trackId)")
        let trackMetadataRaw: TrackMetadataRaw? = try? await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("title, album_title, preview_url, cover_url, background_color, border_color, duration_ms")
            .eq("track_id", value: trackId)
            .single()
            .execute()
            .value
        
        // Convert duration_ms (milliseconds) to duration (seconds) for compatibility
        let trackMetadata = trackMetadataRaw.map { raw in
            TrackMetadata(
                title: raw.title,
                albumTitle: raw.albumTitle,
                previewUrl: raw.previewUrl,
                coverUrl: raw.coverUrl,
                backgroundColor: raw.backgroundColor,
                borderColor: raw.borderColor,
                duration: raw.durationMs.map { $0 / 1000.0 } // Convert ms to seconds
            )
        }
        
        print("🎵 [RhythmGameService] Track metadata - title: \(trackMetadata?.title ?? "nil"), duration: \(trackMetadata?.duration ?? 0)s")
        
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
    
    // SECURITY FIX 2: Replay event structure for backend verification
    struct ReplayEvent: Codable {
        let noteTime: Double // Expected note time in seconds
        let inputTime: Double // When user actually tapped in seconds
        let judgement: String // "perfect", "great", "good", or "miss"
        let lane: Int
        
        enum CodingKeys: String, CodingKey {
            case noteTime = "note_time"
            case inputTime = "input_time"
            case judgement
            case lane
        }
    }
    
    struct SubmitRunResponse: Codable {
        let coinsAwarded: Double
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
    
    private struct ErrorResponse: Codable {
        let error: String?
        let message: String?
    }
    
    func submitRun(
        dropId: Int,
        perfect: Int,
        great: Int,
        good: Int,
        miss: Int,
        maxCombo: Int,
        accuracy: Float,
        durationMs: Int? = nil,
        replayData: [ReplayEvent]? = nil,
        attestationKeyId: String? = nil,
        attestationAssertion: String? = nil,
        signedBodyData: Data? = nil,
        isRetry: Bool = false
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
            "accuracy": AnyCodable(Double(accuracy) / 100.0) // DEPRECATED: Server calculates its own, kept for backwards compatibility
        ]
        
        if let duration = durationMs {
            body["duration_ms"] = AnyCodable(duration)
        }
        
        // SECURITY FIX 2: Include replay data for backend verification
        if let replayEvents = replayData, !replayEvents.isEmpty {
            // Convert ReplayEvent array to dictionary array for JSON encoding
            let replayDataArray: [[String: AnyCodable]] = replayEvents.map { event in
                [
                    "note_time": AnyCodable(event.noteTime),
                    "input_time": AnyCodable(event.inputTime),
                    "judgement": AnyCodable(event.judgement),
                    "lane": AnyCodable(event.lane)
                ]
            }
            body["replay_data"] = AnyCodable(replayDataArray)
            print("🏆 [RhythmGameService] Including \(replayEvents.count) replay events for verification")
        }
        
        do {
            // APP ATTESTATION: If attestation data is provided, use custom HTTP request
            // to send exact signed bytes and headers
            if let signedData = signedBodyData, let keyId = attestationKeyId, let assertion = attestationAssertion {
                print("🔐 [RhythmGameService] Using App Attestation - sending signed body with custom request")
                
                // Get auth token
                let session = try await SupabaseManager.client.auth.session
                let authToken = session.accessToken
                
                let functionURL = SupabaseManager.url
                    .appendingPathComponent("functions/v1/rhythm-game-submit-run")
                    .absoluteString
                guard let url = URL(string: functionURL) else {
                    throw NSError(domain: "RhythmGameService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid function URL"])
                }
                
                // Create request
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue(SupabaseManager.anonKey, forHTTPHeaderField: "apikey")
                request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
                request.setValue(keyId, forHTTPHeaderField: "x-attest-key-id")
                request.setValue(assertion, forHTTPHeaderField: "x-attest-assertion")
                
                // WRAPPER PATTERN: Wrap the signed data in base64 to ensure server receives exact bytes
                // regardless of transport encoding or intermediate proxies.
                // The server will decode this, hash the inner bytes, and verify the signature.
                let base64String = signedData.base64EncodedString()
                let wrapperDict = ["raw_body_base64": base64String]
                let wrapperData = try JSONSerialization.data(withJSONObject: wrapperDict)
                
                request.httpBody = wrapperData // Send the wrapper
                
                // Make request
                let (data, urlResponse) = try await URLSession.shared.data(for: request)
                
                // Check HTTP status
                if let httpResponse = urlResponse as? HTTPURLResponse {
                    if httpResponse.statusCode != 200 {
                        // Parse error response to check for recoverable attestation key drift.
                        if let errorData = try? JSONDecoder().decode(ErrorResponse.self, from: data),
                           isRecoverableDeviceKeyError(errorData) {
                            
                            // Prevent infinite retry loops
                            if isRetry {
                                print("❌ [RhythmGameService] Device registration failed on retry - giving up")
                                throw NSError(domain: "RhythmGameService", code: httpResponse.statusCode, userInfo: [
                                    NSLocalizedDescriptionKey: "Device registration failed after retry. Please restart the app."
                                ])
                            }
                            
                            print("⚠️ [RhythmGameService] Device key rejected - clearing stale key and re-registering")
                            
                            // Clear the stale key from UserDefaults
                            UserDefaults.standard.removeObject(forKey: "TuneTown_Attestation_KeyID")
                            
                            // Get current user ID for re-registration
                            let session = try await SupabaseManager.client.auth.session
                            let userId = session.user.id.uuidString
                            
                            // Re-register device
                            do {
                                try await AttestationService.shared.registerDevice(userId: userId)
                                print("✅ [RhythmGameService] Device re-registered successfully - retrying submission")
                                
                                // Re-sign the request body with the new key
                                let (newKeyId, newAssertion, newSignedBodyData) = try await AttestationService.shared.signRequest(body: body)
                                
                                // Retry the submission with new attestation
                                return try await submitRun(
                                    dropId: dropId,
                                    perfect: perfect,
                                    great: great,
                                    good: good,
                                    miss: miss,
                                    maxCombo: maxCombo,
                                    accuracy: accuracy,
                                    durationMs: durationMs,
                                    replayData: replayData,
                                    attestationKeyId: newKeyId,
                                    attestationAssertion: newAssertion,
                                    signedBodyData: newSignedBodyData,
                                    isRetry: true
                                )
                            } catch {
                                print("❌ [RhythmGameService] Failed to re-register device: \(error)")
                                throw NSError(domain: "RhythmGameService", code: httpResponse.statusCode, userInfo: [
                                    NSLocalizedDescriptionKey: "Device registration failed. Please restart the app."
                                ])
                            }
                        }
                        
                        // For other errors, preserve the server's rejection reason.
                        let serverErrorMessage = serverErrorMessage(from: data) ?? "HTTP error: \(httpResponse.statusCode)"
                        if let errorMessage = String(data: data, encoding: .utf8) {
                            print("❌ [RhythmGameService] HTTP error \(httpResponse.statusCode): \(errorMessage)")
                        }
                        throw NSError(domain: "RhythmGameService", code: httpResponse.statusCode, userInfo: [
                            NSLocalizedDescriptionKey: serverErrorMessage
                        ])
                    }
                }
                
                // Decode response
                // Note: SubmitRunResponse uses explicit CodingKeys for all fields
                // We should NOT use .convertFromSnakeCase when we have explicit CodingKeys
                // as it can cause conflicts
                let decoder = JSONDecoder()
                
                // Log raw response for debugging
                if let responseString = String(data: data, encoding: .utf8) {
                    print("🔍 [RhythmGameService] Raw response: \(responseString)")
                    print("🔍 [RhythmGameService] Response data length: \(data.count) bytes")
                    
                    // Try to parse as JSON to verify it's valid
                    if let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        print("🔍 [RhythmGameService] Parsed JSON keys: \(jsonObject.keys.sorted())")
                        if let coinsAwardedValue = jsonObject["coins_awarded"] {
                            print("🔍 [RhythmGameService] coins_awarded value in JSON: \(coinsAwardedValue) (type: \(type(of: coinsAwardedValue)))")
                        } else {
                            print("❌ [RhythmGameService] coins_awarded NOT found in parsed JSON!")
                        }
                    }
                }
                
                do {
                    let response = try decoder.decode(SubmitRunResponse.self, from: data)
                    print("✅ [RhythmGameService] Score submitted successfully with App Attestation - coinsAwarded: \(response.coinsAwarded), score: \(response.score)")
                    return response
                } catch let decodingError as DecodingError {
                    print("❌ [RhythmGameService] Decoding error: \(decodingError)")
                    if case .keyNotFound(let key, let context) = decodingError {
                        print("❌ [RhythmGameService] Key not found - key: \(key), context: \(context)")
                    }
                    if case .typeMismatch(let type, let context) = decodingError {
                        print("❌ [RhythmGameService] Type mismatch - type: \(type), context: \(context)")
                    }
                    if case .valueNotFound(let type, let context) = decodingError {
                        print("❌ [RhythmGameService] Value not found - type: \(type), context: \(context)")
                    }
                    if case .dataCorrupted(let context) = decodingError {
                        print("❌ [RhythmGameService] Data corrupted - context: \(context)")
                    }
                    throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                        NSLocalizedDescriptionKey: "Failed to decode response: \(decodingError.localizedDescription)"
                    ])
                }
            } else {
                // No attestation - call through Cloudflare proxy instead of direct Supabase
                let response: SubmitRunResponse = try await EdgeFunctionClient.call(
                    "rhythm-game-submit-run",
                    body: body
                )
            
                print("✅ [RhythmGameService] Score submitted successfully - coinsAwarded: \(response.coinsAwarded), score: \(response.score)")
                return response
            }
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
    
    private func isRecoverableDeviceKeyError(_ error: ErrorResponse) -> Bool {
        let errorCode = error.error?.lowercased() ?? ""
        let message = error.message?.lowercased() ?? ""
        
        if errorCode == "device_not_registered" || errorCode == "device_key_invalid" {
            return true
        }
        
        return errorCode == "attestation_verification_failed"
            && (message.contains("device key is invalid")
                || message.contains("invalid device key")
                || message.contains("invalid key"))
    }
    
    private func serverErrorMessage(from data: Data) -> String? {
        if let errorData = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
            return errorData.message ?? errorData.error
        }
        
        return String(data: data, encoding: .utf8)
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
    
    /// Fetches the preview URL for a track from the Deezer API using ISRC
    /// First fetches ISRC from spotify_artist_tracks, then queries Deezer
    /// - Parameter trackId: The Spotify track ID
    /// - Returns: The preview URL string
    /// - Throws: An error if the API call fails or no preview is available
    func fetchDeezerPreviewUrl(trackId: String) async throws -> String {
        print("🎵 [RhythmGameService] fetchDeezerPreviewUrl called for trackId: \(trackId)")
        
        // First, fetch ISRC from spotify_artist_tracks
        struct TrackISRC: Codable {
            let isrc: String?
            
            enum CodingKeys: String, CodingKey {
                case isrc
            }
        }
        
        print("🎵 [RhythmGameService] Fetching ISRC from spotify_artist_tracks for trackId: \(trackId)")
        let trackISRC: TrackISRC? = try? await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("isrc")
            .eq("track_id", value: trackId)
            .single()
            .execute()
            .value
        
        guard let isrc = trackISRC?.isrc, !isrc.isEmpty else {
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "No ISRC found for this track"
            ])
        }
        
        print("✅ [RhythmGameService] Found ISRC: \(isrc), querying Deezer...")
        
        // Deezer supports ISRC search via: https://api.deezer.com/track/isrc:ISRC_CODE
        guard let url = URL(string: "https://api.deezer.com/track/isrc:\(isrc)") else {
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid ISRC code"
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
