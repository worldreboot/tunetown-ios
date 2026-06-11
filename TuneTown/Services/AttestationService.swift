import DeviceCheck
import CryptoKit
import Foundation
import Supabase

/// Service for handling Apple DeviceCheck App Attestation
/// Provides cryptographic verification that requests come from legitimate app instances
class AttestationService {
    static let shared = AttestationService()
    
    private let service = DCAppAttestService.shared
    private let keyIdParams = "TuneTown_Attestation_KeyID"
    
    private init() {}
    
    /// Check if App Attestation is supported on this device
    /// Returns false on simulators or unsupported devices
    var isSupported: Bool {
        return service.isSupported
    }
    
    // MARK: - Key Management
    
    /// Get or Generate Key ID
    /// The Key ID is stored in UserDefaults and reused across app launches
    func getKeyId() async throws -> String {
        if let storedId = UserDefaults.standard.string(forKey: keyIdParams) {
            print("🔐 [AttestationService] Using existing key ID")
            return storedId
        }
        
        print("🔐 [AttestationService] Generating new key ID...")
        let keyId = try await service.generateKey()
        UserDefaults.standard.set(keyId, forKey: keyIdParams)
        print("🔐 [AttestationService] Generated and stored key ID: \(keyId)")
        return keyId
    }
    
    // MARK: - Device Registration
    
    /// Register Device (Call this only when no key exists, or when error recovery requires re-registration)
    /// This creates the cryptographic key pair and proves to the server that this is a valid app instance
    /// 
    /// Registration Logic:
    /// - Happy Path (99%): Key exists in UserDefaults → Skip registration (handled by caller)
    /// - Fresh Install: No key → Register
    /// - Error Recovery: Invalid key detected → Clear key, then call this to re-register
    func registerDevice(userId: String) async throws {
        guard service.isSupported else {
            print("⚠️ [AttestationService] App Attestation not supported (likely simulator) - skipping registration")
            return // Fallback for simulators
        }
        
        // HAPPY PATH: If key already exists, skip registration
        // Error handling in signRequest() will catch edge cases (iCloud restore, etc.)
        // This prevents unnecessary registrations on every app startup
        if UserDefaults.standard.string(forKey: keyIdParams) != nil {
            print("🔐 [AttestationService] Key ID already exists - skipping registration (happy path)")
            print("🔐 [AttestationService] Registration will only occur if key becomes invalid (handled by error recovery)")
            return
        }
        
        // Log the actual Bundle ID being used (for debugging Bundle ID mismatch)
        if let bundleId = Bundle.main.bundleIdentifier {
            print("🔐 [AttestationService] App Bundle ID: \(bundleId)")
        } else {
            print("⚠️ [AttestationService] Could not determine Bundle ID")
        }
        
        print("🔐 [AttestationService] No existing key found - starting device registration for user: \(userId)")
        
        // Get or generate Key ID
        let keyId = try await getKeyId()
        
        // Ask server for a challenge (random string) to prevent replay attacks
        print("🔐 [AttestationService] Requesting challenge from server...")
        struct ChallengeResponse: Codable {
            let challenge: String
        }
        
        // Call through Cloudflare proxy instead of direct Supabase
        let challengeResponse: ChallengeResponse = try await EdgeFunctionClient.call(
            "get-challenge",
            body: [String: String]() as [String: String]
        )
        
        let challenge = challengeResponse.challenge
        print("🔐 [AttestationService] Received challenge from server")
        
        // Create hash of challenge for Apple's attestation API
        guard let challengeData = challenge.data(using: .utf8) else {
            throw NSError(domain: "AttestationService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode challenge"])
        }
        let hash = Data(SHA256.hash(data: challengeData))
        
        // Apple generates the Attestation Object using Secure Enclave
        print("🔐 [AttestationService] Requesting attestation from Apple...")
        let attestation = try await service.attestKey(keyId, clientDataHash: hash)
        print("🔐 [AttestationService] Received attestation from Apple")
        
        // Send to backend for verification and storage
        print("🔐 [AttestationService] Sending attestation to backend...")
        struct RegisterDeviceResponse: Codable {
            let success: Bool
            let message: String?
            let error: String?
        }
        
        struct ErrorResponse: Codable {
            let error: String?
            let message: String?
        }
        
        // Use custom URLSession request to capture detailed error messages
        do {
            // Get auth token
            let session = try await SupabaseManager.client.auth.session
            let authToken = session.accessToken
            
            let functionURL = SupabaseManager.url
                .appendingPathComponent("functions/v1/register-device")
                .absoluteString
            guard let url = URL(string: functionURL) else {
                throw NSError(domain: "AttestationService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid function URL"])
            }
            
            // Prepare body
            let bodyDict: [String: Any] = [
                "key_id": keyId,
                "attestation_object": attestation.base64EncodedString(),
                "challenge": challenge
            ]
            let bodyData = try JSONSerialization.data(withJSONObject: bodyDict)
            
            // Create request
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(SupabaseManager.anonKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
            request.httpBody = bodyData
            
            // Make request
            let (data, urlResponse) = try await URLSession.shared.data(for: request)
            
            // Check HTTP status
            if let httpResponse = urlResponse as? HTTPURLResponse {
                if httpResponse.statusCode != 200 {
                    // Try to decode error response
                    if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                        let errorMsg = errorResponse.error ?? errorResponse.message ?? "Unknown error"
                        print("❌ [AttestationService] HTTP error \(httpResponse.statusCode): \(errorMsg)")
                        throw NSError(domain: "AttestationService", code: httpResponse.statusCode, userInfo: [
                            NSLocalizedDescriptionKey: errorMsg
                        ])
                    } else if let errorString = String(data: data, encoding: .utf8) {
                        print("❌ [AttestationService] HTTP error \(httpResponse.statusCode): \(errorString)")
                        throw NSError(domain: "AttestationService", code: httpResponse.statusCode, userInfo: [
                            NSLocalizedDescriptionKey: errorString
                        ])
                    } else {
                        print("❌ [AttestationService] HTTP error \(httpResponse.statusCode) (no error message)")
                        throw NSError(domain: "AttestationService", code: httpResponse.statusCode, userInfo: [
                            NSLocalizedDescriptionKey: "HTTP error: \(httpResponse.statusCode)"
                        ])
                    }
                }
            }
            
            // Decode success response
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let registerResponse = try decoder.decode(RegisterDeviceResponse.self, from: data)
            
            if registerResponse.success {
                print("✅ [AttestationService] Device registered successfully")
            } else {
                let errorMsg = registerResponse.error ?? registerResponse.message ?? "unknown"
                print("⚠️ [AttestationService] Device registration returned: \(errorMsg)")
                throw NSError(domain: "AttestationService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "Device registration failed: \(errorMsg)"
                ])
            }
        } catch {
            print("❌ [AttestationService] Registration failed: \(error)")
            throw error
        }
    }
    
    // MARK: - Request Signing
    
    /// Sign a Request (Call this when submitting a score)
    /// This creates a cryptographic signature proving the request payload hasn't been tampered with
    /// - Parameter body: The request body dictionary to sign
    /// - Returns: Tuple containing keyId, base64-encoded assertion signature, and the exact JSON data bytes to send
    func signRequest(body: [String: AnyCodable]) async throws -> (keyId: String, assertion: String, signedBodyData: Data) {
        guard service.isSupported else {
            // Handle Simulator: return dummy strings (backend should skip verification in dev)
            print("⚠️ [AttestationService] App Attestation not supported - returning simulator values")
            // For simulator, still create proper JSON data
            let jsonData = try createCanonicalJSON(from: body)
            return ("SIMULATOR", "SIMULATOR", jsonData)
        }
        
        let keyId = try await getKeyId()
        
        // CRITICAL: Convert AnyCodable to plain Swift types and create canonical JSON
        // JSONSerialization is more reliable for mixed types than JSONEncoder with AnyCodable
        let jsonData = try createCanonicalJSON(from: body)
        
        // Verify the JSON string for debugging (sorted keys should be present)
        if let jsonString = String(data: jsonData, encoding: .utf8) {
            print("🔐 [AttestationService] Encoded JSON preview: \(String(jsonString.prefix(200)))...")
        }
        
        // Create hash of the EXACT bytes we will send
        let clientDataHash = Data(SHA256.hash(data: jsonData))
        let hashHex = clientDataHash.map { String(format: "%02x", $0) }.joined()
        print("🔐 [AttestationService] Created hash of request body (\(jsonData.count) bytes): \(hashHex)")
        
        // Apple signs this hash using the Secure Enclave
        print("🔐 [AttestationService] Requesting signature from Apple Secure Enclave...")
        let assertion: Data
        do {
            assertion = try await service.generateAssertion(keyId, clientDataHash: clientDataHash)
        } catch {
            // Catch invalidKey error (Code=3) - this means the Key ID in UserDefaults is stale
            // We must throw a specific error so the UI can trigger a fresh registration
            let nsError = error as NSError
            if nsError.domain == DCError.errorDomain && nsError.code == DCError.invalidKey.rawValue {
                print("❌ [AttestationService] Invalid Key ID detected: \(keyId)")
                print("⚠️ [AttestationService] Clearing stale key and forcing re-registration")
                
                // Clear the bad key immediately
                UserDefaults.standard.removeObject(forKey: keyIdParams)
                
                // Throw a specific error that RhythmGameView or Service can catch to trigger self-healing
                throw NSError(domain: "AttestationService", code: 410, userInfo: [
                    NSLocalizedDescriptionKey: "Device key is invalid (stale). Re-registration required."
                ])
            }
            throw error
        }
        print("✅ [AttestationService] Received signature from Apple")
        
        // Return the EXACT JSON data bytes that were signed
        // The caller must send these exact bytes as the HTTP body
        return (keyId, assertion.base64EncodedString(), jsonData)
    }
    
    /// Helper function to convert [String: AnyCodable] to canonical JSON Data
    /// This recursively converts AnyCodable values to plain Swift types and sorts dictionary keys
    private func createCanonicalJSON(from body: [String: AnyCodable]) throws -> Data {
        // Recursively convert AnyCodable to JSON-serializable types
        func convertToJSONType(_ input: Any) -> Any {
            // Unwrap AnyCodable if present
            if let anyCodable = input as? AnyCodable {
                return convertToJSONType(anyCodable.value)
            }
            
            // Handle dictionaries with AnyCodable values
            if let dict = input as? [String: AnyCodable] {
                return dict.reduce(into: [String: Any]()) { result, pair in
                    result[pair.key] = convertToJSONType(pair.value)
                }
            }
            
            // Handle dictionaries with Any values (might contain AnyCodable)
            if let dict = input as? [String: Any] {
                return dict.reduce(into: [String: Any]()) { result, pair in
                    result[pair.key] = convertToJSONType(pair.value)
                }
            }
            
            // Handle arrays of AnyCodable
            if let array = input as? [AnyCodable] {
                return array.map { convertToJSONType($0) }
            }
            
            // Handle arrays of dictionaries with AnyCodable values (replay_data case)
            if let arrayOfDict = input as? [[String: AnyCodable]] {
                return arrayOfDict.map { dict in
                    dict.reduce(into: [String: Any]()) { result, pair in
                        result[pair.key] = convertToJSONType(pair.value)
                    }
                }
            }
            
            // Handle arrays of dictionaries with Any values
            if let arrayOfDict = input as? [[String: Any]] {
                return arrayOfDict.map { dict in
                    dict.reduce(into: [String: Any]()) { result, pair in
                        result[pair.key] = convertToJSONType(pair.value)
                    }
                }
            }
            
            // Handle arrays of Any
            if let array = input as? [Any] {
                return array.map { convertToJSONType($0) }
            }
            
            // Primitive types pass through: Int, Double, String, Bool, NSNull, etc.
            // JSONSerialization can handle these
            return input
        }
        
        // Convert the body dictionary to JSON-serializable types
        var convertedBody: [String: Any] = [:]
        for (key, value) in body {
            convertedBody[key] = convertToJSONType(value)
        }
        
        // Sort keys alphabetically for canonical JSON
        let sortedKeys = convertedBody.keys.sorted()
        var sortedBody: [String: Any] = [:]
        for key in sortedKeys {
            sortedBody[key] = convertedBody[key]
        }
        
        // Recursively sort nested dictionaries
        func sortDictionaryKeys(_ dict: [String: Any]) -> [String: Any] {
            var sorted: [String: Any] = [:]
            for key in dict.keys.sorted() {
                let value = dict[key]!
                if let nestedDict = value as? [String: Any] {
                    sorted[key] = sortDictionaryKeys(nestedDict)
                } else if let array = value as? [[String: Any]] {
                    sorted[key] = array.map { sortDictionaryKeys($0) }
                } else {
                    sorted[key] = value
                }
            }
            return sorted
        }
        
        let fullySortedBody = sortDictionaryKeys(sortedBody)
        
        // Convert back to [String: AnyCodable] for JSONEncoder (since AnyCodable is Codable)
        let sortedAnyCodableBody = fullySortedBody.reduce(into: [String: AnyCodable]()) { result, pair in
            result[pair.key] = AnyCodable(pair.value)
        }
        
        // Use JSONEncoder with sortedKeys - this ensures deterministic output
        // AnyCodable implements Codable, so JSONEncoder can encode it
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        
        do {
            let jsonData = try encoder.encode(sortedAnyCodableBody)
            return jsonData
        } catch {
            // Fallback to JSONSerialization if encoding fails
            print("⚠️ [AttestationService] JSONEncoder failed: \(error), falling back to JSONSerialization")
            // CRITICAL: Must use .sortedKeys for deterministic output
            return try JSONSerialization.data(withJSONObject: fullySortedBody, options: [.sortedKeys])
        }
    }
}
