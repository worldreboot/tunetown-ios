import Foundation
import Supabase

/// Backend calls for rhythm captures: tickets and encounters (capture-encounter), the song's
/// chart (rhythm-game-get-chart by track id), the fight's run token (start_capture_run) and the
/// attested fight submission (rhythm-game-submit-run with encounter_id).
enum CaptureService {
    private struct ActionRequest: Encodable {
        let action: String
    }

    private struct ChartRequest: Encodable {
        let trackId: String
    }

    static func status() async throws -> CaptureStatusResponse {
        try await action("status")
    }

    static func claimTicket() async throws -> CaptureStatusResponse {
        try await action("claim_ticket")
    }

    /// Spends a ticket on an encounter, or returns the one already open.
    static func startEncounter() async throws -> CaptureStatusResponse {
        try await action("start_encounter")
    }

    private static func action(_ name: String) async throws -> CaptureStatusResponse {
        let response: CaptureStatusResponse = try await EdgeFunctionClient.call(
            "capture-encounter",
            body: ActionRequest(action: name)
        )
        return try response.orThrow()
    }

    /// The chart of the encounter's song. The server only serves it while the encounter is open.
    static func chart(trackId: String) async throws -> RhythmGameService.BeatChartResponse {
        try await EdgeFunctionClient.call("rhythm-game-get-chart", body: ChartRequest(trackId: trackId))
    }

    /// Starts the fight on the server (uses one of the encounter's attempts). Nil if it failed.
    static func startRun(encounterId: Int) async -> String? {
        do {
            let runId: String = try await SupabaseManager.client
                .rpc("start_capture_run", params: ["p_encounter_id": AnyCodable(encounterId)])
                .execute()
                .value
            return runId
        } catch {
            print("⚠️ [CaptureService] Failed to start capture run: \(error)")
            return nil
        }
    }

    // MARK: - Submitting a fight

    private struct ServerError: Decodable {
        let error: String?
        let message: String?
    }

    /// Signs the fight with App Attest and sends it, re-registering the device once if its key
    /// went stale (as RhythmGameService.submitRun does). Returns the server's verdict.
    static func submitFight(payload: [String: AnyCodable], isRetry: Bool = false) async throws -> CaptureFightResult {
        let (keyId, assertion, signedBody) = try await sign(payload)

        let session = try await SupabaseManager.client.auth.session
        let url = SupabaseManager.url.appendingPathComponent("functions/v1/rhythm-game-submit-run")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SupabaseManager.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(keyId, forHTTPHeaderField: "x-attest-key-id")
        request.setValue(assertion, forHTTPHeaderField: "x-attest-assertion")
        // The server hashes these exact bytes, so they travel base64-wrapped.
        request.httpBody = try JSONSerialization.data(withJSONObject: ["raw_body_base64": signedBody.base64EncodedString()])

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard statusCode == 200 else {
            let serverError = try? JSONDecoder().decode(ServerError.self, from: data)
            let code = serverError?.error ?? "http_\(statusCode)"
            if !isRetry, code == "device_not_registered" || code == "device_key_invalid" {
                UserDefaults.standard.removeObject(forKey: "TuneTown_Attestation_KeyID")
                try await AttestationService.shared.registerDevice(userId: session.user.id.uuidString)
                return try await submitFight(payload: payload, isRetry: true)
            }
            throw CollectorError.server(code: code, message: friendlyMessage(code))
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(CaptureSubmitResponse.self, from: data).capture
    }

    private static func sign(_ payload: [String: AnyCodable]) async throws -> (String, String, Data) {
        do {
            return try await AttestationService.shared.signRequest(body: payload)
        } catch {
            let nsError = error as NSError
            guard nsError.domain == "AttestationService", nsError.code == 410 else { throw error }
            let session = try await SupabaseManager.client.auth.session
            try await AttestationService.shared.registerDevice(userId: session.user.id.uuidString)
            return try await AttestationService.shared.signRequest(body: payload)
        }
    }

    private static func friendlyMessage(_ code: String) -> String {
        switch code {
        case "run_token_too_fast", "run_token_not_found", "run_token_invalid", "run_token_required", "run_token_expired":
            return "This fight couldn't be verified. Close it and fight again if you have an attempt left."
        case "run_token_used":
            return "This fight was already submitted."
        case "encounter_closed", "encounter_not_found":
            return "This encounter is over."
        case "feature_disabled":
            return "Captures aren't available right now."
        case "attestation_required", "attestation_verification_failed", "assertion_replayed":
            return "This device couldn't be verified. Please try again."
        default:
            return "Couldn't send your fight. Check your connection and try again."
        }
    }
}
