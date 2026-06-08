import Foundation

class GeneratedCardDesignService {
    static let shared = GeneratedCardDesignService()
    
    private init() {}
    
    func generateDesign(
        userDropId: Int,
        templateId: String? = nil,
        templateImageUrl: String? = nil,
        prompt: String? = nil,
        promptVersion: String? = nil,
        model: String? = nil,
        force: Bool? = nil,
        resolution: String? = nil,
        releaseLabel: String? = nil,
        releaseDate: String? = nil,
        songDuration: String? = nil,
        genre: String? = nil,
        artistRole: String? = nil,
        artistOrigin: String? = nil,
        artistMotifs: [String]? = nil,
        flavorText: String? = nil,
        trackCount: String? = nil,
        totalTime: String? = nil,
        cardNumber: String? = nil,
        spotifyLink: String? = nil,
        spotifyCodeImageUrl: String? = nil,
        includeMetadata: Bool? = nil
    ) async throws -> GeneratedCardDesign? {
        let request = GenerateCardDesignRequest(
            userDropId: userDropId,
            randomDrop: nil,
            albumTemplate: nil,
            templateId: templateId,
            templateImageUrl: templateImageUrl,
            prompt: prompt,
            promptVersion: promptVersion,
            previewPrompt: nil,
            includeMetadata: includeMetadata,
            model: model,
            force: force,
            resolution: resolution,
            releaseLabel: releaseLabel,
            releaseDate: releaseDate,
            songDuration: songDuration,
            genre: genre,
            artistRole: artistRole,
            artistOrigin: artistOrigin,
            artistMotifs: artistMotifs,
            flavorText: flavorText,
            trackCount: trackCount,
            totalTime: totalTime,
            cardNumber: cardNumber,
            spotifyLink: spotifyLink,
            spotifyCodeImageUrl: spotifyCodeImageUrl
        )

        let responseBody: GenerateCardDesignResponse = try await invokeGenerateCardDesign(request)
        return responseBody.design
    }

    func generateDebugDesign(
        userDropId: Int?,
        randomDrop: Bool = false,
        templateImageUrl: String? = nil,
        prompt: String? = nil,
        promptVersion: String? = nil,
        force: Bool = true,
        resolution: String? = nil,
        includeMetadata: Bool = true
    ) async throws -> GeneratedCardDesign? {
        let request = GenerateCardDesignRequest(
            userDropId: userDropId,
            randomDrop: randomDrop,
            albumTemplate: nil,
            templateId: nil,
            templateImageUrl: templateImageUrl,
            prompt: prompt,
            promptVersion: promptVersion,
            previewPrompt: nil,
            includeMetadata: includeMetadata,
            model: nil,
            force: force,
            resolution: resolution,
            releaseLabel: nil,
            releaseDate: nil,
            songDuration: nil,
            genre: nil,
            artistRole: nil,
            artistOrigin: nil,
            artistMotifs: nil,
            flavorText: nil,
            trackCount: nil,
            totalTime: nil,
            cardNumber: nil,
            spotifyLink: nil,
            spotifyCodeImageUrl: nil
        )

        let responseBody: GenerateCardDesignResponse = try await invokeGenerateCardDesign(request)
        return responseBody.design
    }

    func previewPrompt(
        userDropId: Int?,
        randomDrop: Bool = false,
        templateImageUrl: String? = nil,
        prompt: String? = nil,
        promptVersion: String? = nil,
        resolution: String? = nil,
        includeMetadata: Bool = true
    ) async throws -> GenerateCardDesignPreviewResponse {
        let request = GenerateCardDesignRequest(
            userDropId: userDropId,
            randomDrop: randomDrop,
            albumTemplate: nil,
            templateId: nil,
            templateImageUrl: templateImageUrl,
            prompt: prompt,
            promptVersion: promptVersion,
            previewPrompt: true,
            includeMetadata: includeMetadata,
            model: nil,
            force: nil,
            resolution: resolution,
            releaseLabel: nil,
            releaseDate: nil,
            songDuration: nil,
            genre: nil,
            artistRole: nil,
            artistOrigin: nil,
            artistMotifs: nil,
            flavorText: nil,
            trackCount: nil,
            totalTime: nil,
            cardNumber: nil,
            spotifyLink: nil,
            spotifyCodeImageUrl: nil
        )

        return try await invokeGenerateCardDesign(request)
    }

    func generateAlbumTemplate(
        userDropId: Int,
        templateImageUrl: String? = nil,
        prompt: String? = nil,
        promptVersion: String? = nil,
        force: Bool = false,
        resolution: String? = nil,
        includeMetadata: Bool = true
    ) async throws -> AlbumCardTemplate? {
        let request = GenerateCardDesignRequest(
            userDropId: userDropId,
            randomDrop: nil,
            albumTemplate: true,
            templateId: nil,
            templateImageUrl: templateImageUrl,
            prompt: prompt,
            promptVersion: promptVersion,
            previewPrompt: nil,
            includeMetadata: includeMetadata,
            model: nil,
            force: force,
            resolution: resolution,
            releaseLabel: nil,
            releaseDate: nil,
            songDuration: nil,
            genre: nil,
            artistRole: nil,
            artistOrigin: nil,
            artistMotifs: nil,
            flavorText: nil,
            trackCount: nil,
            totalTime: nil,
            cardNumber: nil,
            spotifyLink: nil,
            spotifyCodeImageUrl: nil
        )

        let responseBody: GenerateCardDesignResponse = try await invokeGenerateCardDesign(request)
        return responseBody.template
    }

    private func invokeGenerateCardDesign<T: Decodable>(_ request: GenerateCardDesignRequest) async throws -> T {
        var url = EdgeFunctionClient.baseURL
        url.appendPathComponent("generate-card-design")
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let token = try await EdgeFunctionClient.getAccessToken()
        urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        urlRequest.httpBody = try encoder.encode(request)
        
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw EdgeFunctionError.invalidResponse
        }
        
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw EdgeFunctionError.httpError(status: httpResponse.statusCode, data: data)
        }
        
        let decoder = JSONDecoder()
        return try decoder.decode(T.self, from: data)
    }
    
    func fetchCompletedDesign(userDropId: Int, templateId: String = "default", promptVersion: String = "v2") async throws -> GeneratedCardDesign? {
        let designs: [GeneratedCardDesign] = try await SupabaseManager.client
            .from("generated_card_designs")
            .select()
            .eq("user_drop_id", value: userDropId)
            .eq("template_id", value: templateId)
            .eq("prompt_version", value: promptVersion)
            .eq("status", value: "completed")
            .limit(1)
            .execute()
            .value
        
        return designs.first
    }

    func fetchDesign(id: String) async throws -> GeneratedCardDesign? {
        let designs: [GeneratedCardDesign] = try await SupabaseManager.client
            .from("generated_card_designs")
            .select()
            .eq("id", value: id)
            .limit(1)
            .execute()
            .value

        return designs.first
    }

    func fetchCompletedAlbumTemplate(albumKey: String, templateId: String = "default", promptVersion: String = "v2") async throws -> AlbumCardTemplate? {
        let templates: [AlbumCardTemplate] = try await SupabaseManager.client
            .from("album_card_templates")
            .select()
            .eq("album_key", value: albumKey)
            .eq("template_id", value: templateId)
            .eq("prompt_version", value: promptVersion)
            .eq("status", value: "completed")
            .limit(1)
            .execute()
            .value

        return templates.first
    }

    func fetchAlbumTemplate(id: String) async throws -> AlbumCardTemplate? {
        let templates: [AlbumCardTemplate] = try await SupabaseManager.client
            .from("album_card_templates")
            .select()
            .eq("id", value: id)
            .limit(1)
            .execute()
            .value

        return templates.first
    }
}
