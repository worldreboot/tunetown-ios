import Foundation

struct GeneratedCardDesign: Codable, Identifiable, Hashable {
    let id: String
    let userDropId: Int
    let userId: String
    let status: String
    let generatedImageUrl: String?
    let storagePath: String?
    let templateId: String
    let model: String?
    let promptVersion: String
    let prompt: String?
    let promptContext: [String: AnyCodable]?
    let kieTaskId: String?
    let kieStatus: String?
    let kieResultJson: [String: AnyCodable]?
    let kieErrorCode: String?
    let kieErrorMessage: String?
    let kieCreatedAt: String?
    let kieCompletedAt: String?
    let callbackReceivedAt: String?
    let lastPolledAt: String?
    let callbackToken: String?
    let errorMessage: String?
    let attemptCount: Int?
    let lastRetryReason: String?
    let createdAt: String?
    let updatedAt: String?
    let completedAt: String?
    
    var isCompleted: Bool {
        status == "completed" && generatedImageUrl != nil
    }

    var isProcessing: Bool {
        status == "processing" || status == "pending"
    }

    var isStaleProcessing: Bool {
        isProcessing && Self.isOlderThanRetryWindow(updatedAt ?? kieCreatedAt ?? createdAt)
    }

    fileprivate static func isOlderThanRetryWindow(_ timestamp: String?) -> Bool {
        guard let timestamp,
              let date = ISO8601DateFormatter.generatedCardDesignFormatterWithFractions.date(from: timestamp)
                ?? ISO8601DateFormatter.generatedCardDesignFormatter.date(from: timestamp) else {
            return false
        }
        return Date().timeIntervalSince(date) > 15 * 60
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case userDropId = "user_drop_id"
        case userId = "user_id"
        case status
        case generatedImageUrl = "generated_image_url"
        case storagePath = "storage_path"
        case templateId = "template_id"
        case model
        case promptVersion = "prompt_version"
        case prompt
        case promptContext = "prompt_context"
        case kieTaskId = "kie_task_id"
        case kieStatus = "kie_status"
        case kieResultJson = "kie_result_json"
        case kieErrorCode = "kie_error_code"
        case kieErrorMessage = "kie_error_message"
        case kieCreatedAt = "kie_created_at"
        case kieCompletedAt = "kie_completed_at"
        case callbackReceivedAt = "callback_received_at"
        case lastPolledAt = "last_polled_at"
        case callbackToken = "callback_token"
        case errorMessage = "error_message"
        case attemptCount = "attempt_count"
        case lastRetryReason = "last_retry_reason"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case completedAt = "completed_at"
    }
}

struct GenerateCardDesignRequest: Encodable {
    let userDropId: Int?
    let randomDrop: Bool?
    let albumTemplate: Bool?
    let templateId: String?
    let templateImageUrl: String?
    let prompt: String?
    let promptVersion: String?
    let previewPrompt: Bool?
    let includeMetadata: Bool?
    let model: String?
    let force: Bool?
    let resolution: String?
    let releaseLabel: String?
    let releaseDate: String?
    let songDuration: String?
    let genre: String?
    let artistRole: String?
    let artistOrigin: String?
    let artistMotifs: [String]?
    let flavorText: String?
    let trackCount: String?
    let totalTime: String?
    let cardNumber: String?
    let spotifyLink: String?
    let spotifyCodeImageUrl: String?
}

struct GenerateCardDesignResponse: Decodable {
    let design: GeneratedCardDesign?
    let template: AlbumCardTemplate?
    let error: String?
}

struct AlbumCardTemplate: Codable, Identifiable, Hashable {
    let id: String
    let albumKey: String
    let userId: String
    let sourceUserDropId: Int?
    let status: String
    let generatedImageUrl: String?
    let storagePath: String?
    let templateId: String
    let model: String?
    let promptVersion: String
    let prompt: String?
    let promptContext: [String: AnyCodable]?
    let kieTaskId: String?
    let kieStatus: String?
    let kieResultJson: [String: AnyCodable]?
    let kieErrorCode: String?
    let kieErrorMessage: String?
    let kieCreatedAt: String?
    let kieCompletedAt: String?
    let callbackReceivedAt: String?
    let lastPolledAt: String?
    let callbackToken: String?
    let errorMessage: String?
    let attemptCount: Int?
    let lastRetryReason: String?
    let createdAt: String?
    let updatedAt: String?
    let completedAt: String?

    var isCompleted: Bool {
        status == "completed" && generatedImageUrl != nil
    }

    var isProcessing: Bool {
        status == "processing" || status == "pending"
    }

    var isStaleProcessing: Bool {
        isProcessing && GeneratedCardDesign.isOlderThanRetryWindow(updatedAt ?? kieCreatedAt ?? createdAt)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case albumKey = "album_key"
        case userId = "user_id"
        case sourceUserDropId = "source_user_drop_id"
        case status
        case generatedImageUrl = "generated_image_url"
        case storagePath = "storage_path"
        case templateId = "template_id"
        case model
        case promptVersion = "prompt_version"
        case prompt
        case promptContext = "prompt_context"
        case kieTaskId = "kie_task_id"
        case kieStatus = "kie_status"
        case kieResultJson = "kie_result_json"
        case kieErrorCode = "kie_error_code"
        case kieErrorMessage = "kie_error_message"
        case kieCreatedAt = "kie_created_at"
        case kieCompletedAt = "kie_completed_at"
        case callbackReceivedAt = "callback_received_at"
        case lastPolledAt = "last_polled_at"
        case callbackToken = "callback_token"
        case errorMessage = "error_message"
        case attemptCount = "attempt_count"
        case lastRetryReason = "last_retry_reason"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case completedAt = "completed_at"
    }
}

private extension ISO8601DateFormatter {
    static let generatedCardDesignFormatterWithFractions: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static let generatedCardDesignFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
}

struct GenerateCardDesignPreviewResponse: Decodable {
    let prompt: String?
    let promptContext: [String: AnyCodable]?
    let promptTailoring: [String: AnyCodable]?
    let promptTailoringError: String?
    let promptVersion: String?
    let promptTailoringModel: String?
    let model: String?
    let references: CardDesignReferences?
    let wouldGenerate: Bool?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case prompt
        case promptContext = "prompt_context"
        case promptTailoring = "prompt_tailoring"
        case promptTailoringError = "prompt_tailoring_error"
        case promptVersion = "prompt_version"
        case promptTailoringModel = "prompt_tailoring_model"
        case model
        case references
        case wouldGenerate = "would_generate"
        case error
    }
}

struct CardDesignReferences: Decodable, Hashable {
    let coverArtUrl: String?
    let templateImageUrl: String?
    let imageUrls: [String]?

    enum CodingKeys: String, CodingKey {
        case coverArtUrl = "cover_art_url"
        case templateImageUrl = "template_image_url"
        case imageUrls = "image_urls"
    }
}
