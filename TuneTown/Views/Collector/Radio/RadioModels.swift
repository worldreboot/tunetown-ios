import Foundation

/// One stretch of air time for a station: it plays at `frequency` (MHz) from `startMs` to `endMs`
/// after the session started, then drifts somewhere else.
struct RadioWindow: Decodable, Hashable {
    let startMs: Int
    let endMs: Int
    let frequency: Double
    let bandWidth: Double?
}

/// A hidden station. The app gets its schedule, rarity and a clip of its song, never the song's
/// name: that only arrives in the card once the player records it.
struct RadioStation: Decodable, Identifiable {
    let stationId: String
    let rarity: String
    /// Half-width of the band in MHz: how close to the centre the dial must be to record.
    let bandWidth: Double
    let windows: [RadioWindow]
    let clipBase64: String?
    let clipDurationMs: Int?

    var id: String { stationId }

    var clipData: Data? { clipBase64.flatMap { Data(base64Encoded: $0) } }
}

struct RadioSessionResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let sessionId: String?
    /// How far into the session the server was when it answered.
    let elapsedMs: Int?
    let sessionMs: Int?
    let lockMs: Int?
    let capturesPerDay: Int?
    let capturesLeft: Int?
    let stations: [RadioStation]?
}

struct RadioCaptureResponse: CollectorResponse {
    let status: String
    let code: String?
    let message: String?
    let card: GrantedCard?
    let capturesLeft: Int?
    let capturesPerDay: Int?
}

enum RadioService {
    private struct SessionRequest: Encodable {}

    private struct CaptureRequest: Encodable {
        let sessionId: String
        let stationId: String
        let frequency: Double
        let clientElapsedMs: Int
    }

    /// Switches the radio on: a fresh session of hidden stations.
    static func startSession() async throws -> RadioSessionResponse {
        let response: RadioSessionResponse = try await EdgeFunctionClient.call("radio-session", body: SessionRequest())
        return try response.orThrow()
    }

    /// Records a station. The server judges it on its own clock; `elapsedMs` is the app's count
    /// since the session started, to make up for the time the request takes.
    static func capture(sessionId: String, stationId: String, frequency: Double, elapsedMs: Int) async throws -> RadioCaptureResponse {
        let response: RadioCaptureResponse = try await EdgeFunctionClient.call(
            "radio-capture",
            body: CaptureRequest(sessionId: sessionId, stationId: stationId, frequency: frequency, clientElapsedMs: elapsedMs)
        )
        return try response.orThrow()
    }
}
