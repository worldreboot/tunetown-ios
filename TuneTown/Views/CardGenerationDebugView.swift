#if DEBUG
import SwiftUI

struct CardGenerationDebugView: View {
    let onClose: () -> Void

    @State private var dropSearchQuery = ""
    @State private var dropSearchResults: [CardGenerationDebugDrop] = []
    @State private var selectedDrop: CardGenerationDebugDrop?
    @State private var isSearchingDrops = false
    @State private var userDropIdText = ""
    @State private var promptVersion = CardGenerationDebugView.defaultPromptVersion()
    @State private var templateImageUrl = ""
    @State private var customPrompt = ""
    @State private var resolution = "2K"
    @State private var force = true
    @State private var includeMetadata = true

    @State private var isLoading = false
    @State private var statusMessage = "Idle"
    @State private var errorMessage: String?
    @State private var previewResponse: GenerateCardDesignPreviewResponse?
    @State private var design: GeneratedCardDesign?
    @State private var albumTemplate: AlbumCardTemplate?
    @State private var flavorTextPreview: CardGenerationDebugFlavorText?
    @State private var resolvedSelectedDropPopularity: Int?
    @State private var resolvedSelectedDropGenreIconName: String?
    @State private var isLoadingFlavorText = false
    @State private var pollTask: Task<Void, Never>?

    private let resolutions = ["1K", "2K", "4K"]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        controls
                        dropSearch
                        actions
                        status
                        imagePreview
                        flavorTextPreviewSection
                        promptPreview
                        referencesPreview
                        designDetails
                    }
                    .padding(16)
                }
            }
        }
        .onDisappear {
            pollTask?.cancel()
        }
        .task {
            if dropSearchResults.isEmpty {
                await searchDrops(queryOverride: "")
            }
        }
    }

    private var header: some View {
        HStack {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
            }

            Text("Card Generation Lab")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.black)
    }

    private var controls: some View {
        debugSection("Request") {
            debugTextField("User drop ID", text: $userDropIdText, keyboardType: .numberPad)
            debugTextField("Prompt version", text: $promptVersion)
            debugTextField("Template URL override", text: $templateImageUrl)

            VStack(alignment: .leading, spacing: 8) {
                Text("Custom prompt suffix")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.gray)
                TextEditor(text: $customPrompt)
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundColor(.white)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 90)
                    .padding(8)
                    .background(Color(red: 24/255, green: 24/255, blue: 24/255))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Picker("Resolution", selection: $resolution) {
                ForEach(resolutions, id: \.self) { value in
                    Text(value).tag(value)
                }
            }
            .pickerStyle(.segmented)

            Toggle("Force new generation", isOn: $force)
                .foregroundColor(.white)
            Toggle("Include metadata", isOn: $includeMetadata)
                .foregroundColor(.white)
        }
    }

    private var dropSearch: some View {
        debugSection("Backend Drop Search") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    TextField("Track, artist, or album", text: $dropSearchQuery)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 15))
                        .foregroundColor(.white)
                        .padding(10)
                        .background(Color(red: 24/255, green: 24/255, blue: 24/255))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .onSubmit {
                            Task { await searchDrops() }
                        }

                    Button {
                        Task { await searchDrops() }
                    } label: {
                        if isSearchingDrops {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        } else {
                            Image(systemName: "magnifyingglass")
                        }
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.black)
                    .frame(width: 44, height: 44)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .disabled(isSearchingDrops)
                }

                HStack(spacing: 10) {
                    debugSmallButton("Recent", systemImage: "clock") {
                        Task { await searchDrops(queryOverride: "") }
                    }

                    if selectedDrop != nil {
                        debugSmallButton("Clear", systemImage: "xmark") {
                            selectedDrop = nil
                            userDropIdText = ""
                            flavorTextPreview = nil
                            resolvedSelectedDropPopularity = nil
                            resolvedSelectedDropGenreIconName = nil
                            isLoadingFlavorText = false
                        }
                    }
                }

                if let selectedDrop {
                    selectedDropSummary(selectedDrop)
                }

                if !dropSearchResults.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(dropSearchResults) { drop in
                            dropResultRow(drop)
                        }
                    }
                }
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                debugButton("Preview", systemImage: "doc.text.magnifyingglass") {
                    Task { await preview(random: false) }
                }
                debugButton("Generate", systemImage: "sparkles") {
                    Task { await generate(random: false) }
                }
            }

            HStack(spacing: 10) {
                debugButton("Random Preview", systemImage: "shuffle") {
                    Task { await preview(random: true) }
                }
                debugButton("Random Generate", systemImage: "wand.and.stars") {
                    Task { await generate(random: true) }
                }
            }

            debugButton("Generate Album Template", systemImage: "rectangle.stack.fill") {
                Task { await generateAlbumTemplate() }
            }

            if let design {
                debugButton("Refresh Status", systemImage: "arrow.clockwise") {
                    Task { await refreshDesign(id: design.id) }
                }
            }
            if let albumTemplate {
                debugButton("Refresh Album Template", systemImage: "arrow.clockwise") {
                    Task { await refreshAlbumTemplate(id: albumTemplate.id) }
                }
            }
        }
        .disabled(isLoading)
        .opacity(isLoading ? 0.6 : 1)
    }

    private var status: some View {
        debugSection("Status") {
            HStack(spacing: 10) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                }
                Text(statusMessage)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                Spacer()
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(Color(red: 255/255, green: 107/255, blue: 107/255))
                    .textSelection(.enabled)
            }
        }
    }

    @ViewBuilder
    private var imagePreview: some View {
        if let imageUrl = albumTemplate?.generatedImageUrl ?? design?.generatedImageUrl, let url = URL(string: imageUrl) {
            debugSection("Generated Image") {
                CachedAsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .frame(maxWidth: .infinity, minHeight: 240)
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .overlay(alignment: .bottom) {
                                albumFlavorTextOverlay
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    case .failure:
                        Text("Failed to load generated image.")
                            .foregroundColor(.red)
                    @unknown default:
                        EmptyView()
                    }
                }

                debugValue("URL", imageUrl)
            }
        }
    }

    @ViewBuilder
    private var albumFlavorTextOverlay: some View {
        if albumTemplate?.isCompleted == true,
           let flavorTextPreview,
           !flavorTextPreview.lyrics.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    debugFlavorBadgeRow

                    HStack(alignment: .center, spacing: 8) {
                        Text(flavorTextPreview.title)
                            .font(.pokemonCardTitle(size: 45))
                            .foregroundColor(.white)
                            .blackTextOutline(width: 0.9)
                            .lineLimit(1)
                            .minimumScaleFactor(0.45)

                        Spacer(minLength: 8)

                        if let duration = flavorTextPreview.durationText {
                            Text(duration)
                                .font(.pokemonCardTitle(size: 45))
                                .foregroundColor(.white)
                                .blackTextOutline(width: 0.9)
                                .lineLimit(1)
                                .minimumScaleFactor(0.45)
                        }
                    }
                }

                Text(flavorTextPreview.lyrics.cardFlavorParagraphText)
                    .font(.pokemonCardBody(size: 14))
                    .foregroundColor(.white)
                    .blackTextOutline(width: 0.45)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .lineSpacing(2)
            }
            .shadow(color: .black.opacity(0.6375), radius: 1.5, x: 0, y: 0.75)
            .padding(.horizontal, 23)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var debugFlavorBadgeRow: some View {
        HStack(spacing: 4) {
            ForEach(debugFlavorBadgeUrls, id: \.self) { url in
                CachedAsyncImage(url: url, transaction: Transaction(animation: nil)) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFit()
                    } else {
                        Circle()
                            .fill(Color.white.opacity(0.16))
                    }
                }
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.16))
                )
            }
        }
        .frame(height: 28)
    }

    private var debugFlavorBadgeUrls: [URL] {
        Self.typeIconUrls(
            popularity: selectedDrop?.spotifyPopularity ?? resolvedSelectedDropPopularity,
            genreIconName: resolvedSelectedDropGenreIconName
        )
    }

    @ViewBuilder
    private var promptPreview: some View {
        if let prompt = previewResponse?.prompt ?? design?.prompt {
            debugSection("Prompt") {
                Text(prompt)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.white)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(red: 18/255, green: 18/255, blue: 18/255))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        } else if let storedPrompt = designPrompt {
            debugSection("Prompt") {
                Text(storedPrompt)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.white)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(red: 18/255, green: 18/255, blue: 18/255))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    @ViewBuilder
    private var flavorTextPreviewSection: some View {
        if selectedDrop != nil || flavorTextPreview != nil || isLoadingFlavorText {
            debugSection("Flavor Text Preview") {
                if let selectedDrop {
                    debugValue("Source", "\(selectedDrop.artistName) - \(selectedDrop.trackName)")
                }

                if isLoadingFlavorText {
                    HStack(spacing: 10) {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        Text("Fetching lyrics...")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                    }
                } else if let flavorTextPreview, !flavorTextPreview.lyrics.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            debugFlavorBadgeRow

                            HStack(alignment: .center, spacing: 8) {
                                Text(flavorTextPreview.title)
                                    .font(.pokemonCardTitle(size: 45))
                                    .foregroundColor(.white)
                                    .blackTextOutline(width: 0.9)
                                    .lineLimit(1)

                                Spacer()
                                if let duration = flavorTextPreview.durationText {
                                    Text(duration)
                                        .font(.pokemonCardTitle(size: 45))
                                        .foregroundColor(.white)
                                        .blackTextOutline(width: 0.9)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.45)
                                }
                            }
                        }

                        Text(flavorTextPreview.lyrics.cardFlavorParagraphText)
                            .font(.pokemonCardBody(size: 16))
                            .foregroundColor(.white)
                            .blackTextOutline(width: 0.45)
                            .lineSpacing(3)
                            .textSelection(.enabled)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(red: 18/255, green: 18/255, blue: 18/255))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Text("No LRCLIB lyrics found for this drop yet.")
                        .font(.system(size: 13))
                        .foregroundColor(.gray)
                }

                if selectedDrop != nil {
                    debugSmallButton("Refresh Flavor Text", systemImage: "text.quote") {
                        Task { await loadFlavorTextPreview() }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var referencesPreview: some View {
        let references = previewResponse?.references ?? promptContextReferences
        if references != nil {
            debugSection("Input Images") {
                if let template = references?.templateImageUrl {
                    debugValue("Template", template)
                }
                if let cover = references?.coverArtUrl {
                    debugValue("Cover", cover)
                }
                if let imageUrls = references?.imageUrls {
                    ForEach(Array(imageUrls.enumerated()), id: \.offset) { index, url in
                        debugValue("Image \(index + 1)", url)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var designDetails: some View {
        if let design {
            debugSection("Design") {
                debugValue("Design ID", design.id)
                debugValue("Drop ID", String(design.userDropId))
                debugValue("Status", design.status)
                debugValue("Kie status", design.kieStatus ?? "")
                debugValue("Kie task", design.kieTaskId ?? "")
                debugValue("Prompt version", design.promptVersion)
                debugValue("Error", design.errorMessage ?? design.kieErrorMessage ?? "")
            }
        }
        if let albumTemplate {
            debugSection("Album Template") {
                debugValue("Template ID", albumTemplate.id)
                debugValue("Album key", albumTemplate.albumKey)
                debugValue("Source drop", String(albumTemplate.sourceUserDropId ?? 0))
                debugValue("Status", albumTemplate.status)
                debugValue("Kie status", albumTemplate.kieStatus ?? "")
                debugValue("Kie task", albumTemplate.kieTaskId ?? "")
                debugValue("Prompt version", albumTemplate.promptVersion)
                debugValue("Error", albumTemplate.errorMessage ?? albumTemplate.kieErrorMessage ?? "")
            }
        }
    }

    private var designPrompt: String? {
        design?.prompt
    }

    private var promptContextReferences: CardDesignReferences? {
        guard let references = design?.promptContext?["references"]?.value as? [String: Any] else {
            return nil
        }
        return CardDesignReferences(
            coverArtUrl: references["cover_art_url"] as? String,
            templateImageUrl: references["template_image_url"] as? String,
            imageUrls: references["image_urls"] as? [String]
        )
    }

    private func preview(random: Bool) async {
        guard let userDropId = validatedDropId(random: random) else { return }
        beginRequest("Previewing prompt...")
        do {
            let response = try await GeneratedCardDesignService.shared.previewPrompt(
                userDropId: userDropId,
                randomDrop: random,
                templateImageUrl: nilIfBlank(templateImageUrl),
                prompt: nilIfBlank(customPrompt),
                promptVersion: nilIfBlank(promptVersion),
                resolution: resolution,
                includeMetadata: includeMetadata
            )
            previewResponse = response
            design = nil
            albumTemplate = nil
            await loadFlavorTextPreview(for: selectedDrop)
            statusMessage = random ? "Random preview ready" : "Preview ready"
            isLoading = false
        } catch {
            guard !isCancellation(error) else {
                isLoading = false
                statusMessage = "Preview cancelled"
                return
            }
            fail(error)
        }
    }

    private func generate(random: Bool) async {
        guard let userDropId = validatedDropId(random: random) else { return }
        beginRequest(random ? "Generating random drop..." : "Generating card...")
        do {
            let generated = try await GeneratedCardDesignService.shared.generateDebugDesign(
                userDropId: userDropId,
                randomDrop: random,
                templateImageUrl: nilIfBlank(templateImageUrl),
                prompt: nilIfBlank(customPrompt),
                promptVersion: nilIfBlank(promptVersion),
                force: force,
                resolution: resolution,
                includeMetadata: includeMetadata
            )
            previewResponse = nil
            design = generated
            albumTemplate = nil
            await loadFlavorTextPreview(for: selectedDrop)
            statusMessage = "Submitted generation"
            isLoading = false

            if let generated, generated.isProcessing {
                startPolling(id: generated.id)
            }
        } catch {
            guard !isCancellation(error) else {
                isLoading = false
                statusMessage = "Generation cancelled"
                return
            }
            fail(error)
        }
    }

    private func generateAlbumTemplate() async {
        guard let userDropId = validatedDropId(random: false) else { return }
        beginRequest("Generating album template...")
        do {
            let template = try await GeneratedCardDesignService.shared.generateAlbumTemplate(
                userDropId: userDropId,
                templateImageUrl: nilIfBlank(templateImageUrl),
                prompt: nilIfBlank(customPrompt),
                promptVersion: nilIfBlank(promptVersion),
                force: force,
                resolution: resolution,
                includeMetadata: includeMetadata
            )
            previewResponse = nil
            design = nil
            albumTemplate = template
            await loadFlavorTextPreview(for: selectedDrop)
            statusMessage = "Submitted album template"
            isLoading = false

            if let template, template.isProcessing {
                startAlbumTemplatePolling(id: template.id)
            }
        } catch {
            guard !isCancellation(error) else {
                isLoading = false
                statusMessage = "Album template generation cancelled"
                return
            }
            fail(error)
        }
    }

    private func startPolling(id: String) {
        pollTask?.cancel()
        pollTask = Task {
            for _ in 0..<36 {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                await refreshDesign(id: id, quiet: true)
                if design?.isProcessing == false { return }
            }
            await MainActor.run {
                statusMessage = "Polling timed out; use Refresh Status"
            }
        }
    }

    private func refreshDesign(id: String, quiet: Bool = false) async {
        if !quiet {
            beginRequest("Refreshing status...")
        }
        do {
            if let fetched = try await GeneratedCardDesignService.shared.fetchDesign(id: id) {
                design = fetched
                statusMessage = fetched.isCompleted ? "Completed" : "Status: \(fetched.status)"
            }
            isLoading = false
        } catch {
            guard !isCancellation(error) else {
                if !quiet {
                    isLoading = false
                    statusMessage = "Refresh cancelled"
                }
                return
            }
            fail(error)
        }
    }

    private func startAlbumTemplatePolling(id: String) {
        pollTask?.cancel()
        pollTask = Task {
            for _ in 0..<36 {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                await refreshAlbumTemplate(id: id, quiet: true)
                if albumTemplate?.isProcessing == false { return }
            }
            await MainActor.run {
                statusMessage = "Album template polling timed out; use Refresh Album Template"
            }
        }
    }

    private func refreshAlbumTemplate(id: String, quiet: Bool = false) async {
        if !quiet {
            beginRequest("Refreshing album template...")
        }
        do {
            if let fetched = try await GeneratedCardDesignService.shared.fetchAlbumTemplate(id: id) {
                albumTemplate = fetched
                statusMessage = fetched.isCompleted ? "Album template completed" : "Album template status: \(fetched.status)"
            }
            isLoading = false
        } catch {
            guard !isCancellation(error) else {
                if !quiet {
                    isLoading = false
                    statusMessage = "Album template refresh cancelled"
                }
                return
            }
            fail(error)
        }
    }

    private func searchDrops(queryOverride: String? = nil) async {
        isSearchingDrops = true
        errorMessage = nil
        let query = queryOverride ?? dropSearchQuery

        do {
            let results = try await CardGenerationDebugDropSearchService.shared.searchDrops(query: query, limit: 25)
            dropSearchResults = results
            if results.isEmpty {
                statusMessage = "No matching drops found"
            } else {
                statusMessage = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Loaded recent drops"
                    : "Found \(results.count) matching drops"
            }
        } catch {
            guard !isCancellation(error) else {
                isSearchingDrops = false
                return
            }
            errorMessage = describe(error)
            statusMessage = "Drop search failed"
        }

        isSearchingDrops = false
    }

    private func selectDrop(_ drop: CardGenerationDebugDrop) {
        selectedDrop = drop
        userDropIdText = String(drop.id)
        previewResponse = nil
        design = nil
        albumTemplate = nil
        flavorTextPreview = nil
        resolvedSelectedDropPopularity = nil
        resolvedSelectedDropGenreIconName = nil
        statusMessage = "Selected \(drop.trackName)"
        Task {
            await loadFlavorTextPreview(for: drop)
            await loadBadgeMetadataPreview(for: drop)
        }
    }

    private func loadBadgeMetadataPreview(for drop: CardGenerationDebugDrop?) async {
        guard let drop else {
            resolvedSelectedDropPopularity = nil
            resolvedSelectedDropGenreIconName = nil
            return
        }

        let metadata = await CardGenerationDebugTrackMetadataService.shared.metadata(
            spotifyTrackId: drop.spotifyTrackId,
            artistSpotifyId: drop.artistSpotifyId
        )
        guard selectedDrop?.id == drop.id else { return }
        resolvedSelectedDropGenreIconName = metadata?.genreIconName
        resolvedSelectedDropPopularity = drop.spotifyPopularity == nil ? metadata?.popularity : nil
    }

    private func loadFlavorTextPreview() async {
        await loadFlavorTextPreview(for: selectedDrop)
    }

    private func loadFlavorTextPreview(for drop: CardGenerationDebugDrop?) async {
        guard let drop else {
            flavorTextPreview = nil
            isLoadingFlavorText = false
            return
        }

        isLoadingFlavorText = true
        let text = await CardGenerationDebugFlavorTextService.shared.flavorText(
            artistName: drop.artistName,
            trackName: drop.trackName,
            spotifyTrackId: drop.spotifyTrackId
        )
        guard selectedDrop?.id == drop.id else { return }
        flavorTextPreview = text
        isLoadingFlavorText = false
    }

    private func validatedDropId(random: Bool) -> Int? {
        errorMessage = nil
        if random { return nil }
        if let selectedDrop {
            return selectedDrop.id
        }
        guard let id = Int(userDropIdText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            errorMessage = "Select a drop from backend search, enter a numeric userDropId, or use a random action."
            return nil
        }
        return id
    }

    private func beginRequest(_ message: String) {
        pollTask?.cancel()
        isLoading = true
        errorMessage = nil
        statusMessage = message
    }

    private func fail(_ error: Error) {
        isLoading = false
        statusMessage = "Failed"
        errorMessage = describe(error)
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }

        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }

        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }

    private func describe(_ error: Error) -> String {
        if case let EdgeFunctionError.httpError(status, data) = error {
            let body = String(data: data, encoding: .utf8) ?? ""
            return "HTTP \(status): \(body)"
        }
        return String(describing: error)
    }

    private func nilIfBlank(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func debugSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.gray)
            content()
        }
        .padding(12)
        .background(Color(red: 12/255, green: 12/255, blue: 12/255))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func debugTextField(_ title: String, text: Binding<String>, keyboardType: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.gray)
            TextField(title, text: text)
                .keyboardType(keyboardType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(size: 15))
                .foregroundColor(.white)
                .padding(10)
                .background(Color(red: 24/255, green: 24/255, blue: 24/255))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func debugButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func debugSmallButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.black)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func selectedDropSummary(_ drop: CardGenerationDebugDrop) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Selected Drop")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.gray)
            Text(drop.displayTitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
            Text(drop.displaySubtitle)
                .font(.system(size: 12))
                .foregroundColor(.gray)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 24/255, green: 24/255, blue: 24/255))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func dropResultRow(_ drop: CardGenerationDebugDrop) -> some View {
        Button {
            selectDrop(drop)
        } label: {
            HStack(spacing: 10) {
                coverThumbnail(drop.imageUrl)

                VStack(alignment: .leading, spacing: 3) {
                    Text(drop.trackName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(drop.displaySubtitle)
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                        .lineLimit(2)
                }

                Spacer()

                Text("#\(drop.id)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.gray)

                Image(systemName: selectedDrop?.id == drop.id ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(selectedDrop?.id == drop.id ? .white : .gray)
            }
            .padding(10)
            .background(Color(red: 18/255, green: 18/255, blue: 18/255))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func coverThumbnail(_ imageUrl: String?) -> some View {
        if let imageUrl, let url = URL(string: imageUrl) {
            CachedAsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                default:
                    Color(red: 36/255, green: 36/255, blue: 36/255)
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            Color(red: 36/255, green: 36/255, blue: 36/255)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private func debugValue(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.gray)
            Text(value.isEmpty ? "-" : value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(.white)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private static func defaultPromptVersion() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "debug-\(formatter.string(from: Date()))"
    }

    private static func typeIconUrls(popularity: Int?, genreIconName: String?) -> [URL] {
        guard let genreIconName else { return [] }
        let count = badgeCount(for: popularity)
        guard count > 0 else { return [] }

        let baseUrl = "https://tpytbblqqibzpxdhkyat.supabase.co/storage/v1/object/public/images/type-icons"
        return (0..<count).compactMap { _ in
            URL(string: "\(baseUrl)/\(genreIconName).png")
        }
    }

    private static func badgeCount(for popularity: Int?) -> Int {
        guard let popularity else { return 1 }
        return max(1, min(5, Int(ceil(Double(max(0, popularity)) / 20.0))))
    }
}

private struct CardGenerationDebugDrop: Codable, Identifiable, Hashable {
    let id: Int
    let userId: String
    let spotifyTrackId: String?
    let artistSpotifyId: String?
    let trackName: String
    let artistName: String
    let albumName: String?
    let imageUrl: String?
    let spotifyPopularity: Int?
    let rarityTier: String?
    let droppedAt: String?

    var displayTitle: String {
        "\(trackName) - \(artistName)"
    }

    var displaySubtitle: String {
        [artistName, albumName, rarityTier].compactMap { value in
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed?.isEmpty == false ? trimmed : nil
        }
        .joined(separator: " • ")
    }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case spotifyTrackId = "spotify_track_id"
        case artistSpotifyId = "artist_spotify_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case spotifyPopularity = "spotify_popularity"
        case rarityTier = "rarity_tier"
        case droppedAt = "dropped_at"
    }
}

private final class CardGenerationDebugDropSearchService {
    static let shared = CardGenerationDebugDropSearchService()

    private init() {}

    func searchDrops(query: String, limit: Int) async throws -> [CardGenerationDebugDrop] {
        let user = try await SupabaseManager.client.auth.session.user
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        var request = SupabaseManager.client
            .from("user_drops")
            .select("""
                id,
                user_id,
                spotify_track_id,
                artist_spotify_id,
                track_name,
                artist_name,
                album_name,
                image_url,
                spotify_popularity,
                rarity_tier,
                dropped_at
            """)
            .eq("user_id", value: user.id)
            .eq("is_opened", value: true)

        if !trimmedQuery.isEmpty {
            let escapedQuery = trimmedQuery
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "%", with: "\\%")
                .replacingOccurrences(of: "_", with: "\\_")
                .replacingOccurrences(of: ",", with: "\\,")
            request = request.or("track_name.ilike.%\(escapedQuery)%,artist_name.ilike.%\(escapedQuery)%,album_name.ilike.%\(escapedQuery)%")
        }

        return try await request
            .order("dropped_at", ascending: false)
            .limit(limit)
            .execute()
            .value
    }
}

private actor CardGenerationDebugFlavorTextService {
    static let shared = CardGenerationDebugFlavorTextService()

    private var cache: [String: CardGenerationDebugFlavorText?] = [:]

    private init() {}

    func flavorText(artistName: String, trackName: String, spotifyTrackId: String?) async -> CardGenerationDebugFlavorText? {
        let key = spotifyTrackId ?? "\(artistName)-\(trackName)"
        if let cached = cache[key] {
            return cached
        }

        guard var components = URLComponents(string: "https://lrclib.net/api/get") else {
            cache[key] = nil
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "artist_name", value: artistName),
            URLQueryItem(name: "track_name", value: trackName)
        ]

        guard let url = components.url else {
            cache[key] = nil
            return nil
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
                cache[key] = nil
                return nil
            }

            let lyrics = try JSONDecoder().decode(CardGenerationDebugLRCLibLyricsResponse.self, from: data)
            guard let text = Self.pickFlavorLines(from: lyrics.plainLyrics) else {
                cache[key] = nil
                return nil
            }
            let flavorText = CardGenerationDebugFlavorText(
                title: trackName,
                durationText: Self.formatDuration(lyrics.duration),
                lyrics: text
            )
            cache[key] = flavorText
            return flavorText
        } catch {
            cache[key] = nil
            return nil
        }
    }

    private static func pickFlavorLines(from lyrics: String?) -> String? {
        guard let lyrics else { return nil }
        let lines = lyrics
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { line in
                !line.isEmpty &&
                !line.hasPrefix("[") &&
                !line.hasSuffix("]") &&
                line.count <= 90
            }

        guard !lines.isEmpty else { return nil }
        return lines.prefix(3).map(Self.sentenceText).joined(separator: " ").cardFlavorParagraphText
    }

    private static func sentenceText(_ line: String) -> String {
        let normalizedLine = line.cardFlavorParagraphText
        guard let last = normalizedLine.last else { return normalizedLine }
        return ".!?".contains(last) ? normalizedLine : "\(normalizedLine)."
    }

    private static func formatDuration(_ duration: Double?) -> String? {
        guard let duration, duration.isFinite, duration > 0 else { return nil }
        let totalSeconds = Int(duration.rounded())
        return "\(totalSeconds / 60):\(String(format: "%02d", totalSeconds % 60))"
    }
}

private struct CardGenerationDebugFlavorText: Equatable {
    let title: String
    let durationText: String?
    let lyrics: String
}

private struct CardGenerationDebugLRCLibLyricsResponse: Decodable {
    let plainLyrics: String?
    let duration: Double?
}

private actor CardGenerationDebugTrackMetadataService {
    static let shared = CardGenerationDebugTrackMetadataService()

    private var cache: [String: CardGenerationDebugTrackBadgeMetadata?] = [:]

    private init() {}

    func metadata(spotifyTrackId: String?, artistSpotifyId: String?) async -> CardGenerationDebugTrackBadgeMetadata? {
        if let artistSpotifyId, !artistSpotifyId.isEmpty {
            let directKey = "artist:\(artistSpotifyId):track:\(spotifyTrackId ?? "")"
            if let cached = cache[directKey] {
                return cached
            }

            do {
                let genres = try await artistGenres(artistSpotifyId: artistSpotifyId)
                let popularity = try await trackPopularity(spotifyTrackId: spotifyTrackId)
                let metadata = CardGenerationDebugTrackBadgeMetadata(
                    popularity: popularity,
                    genreIconName: CardGenerationDebugGenreTypeIconMapper.iconName(for: genres)
                )
                cache[directKey] = metadata
                return metadata
            } catch {
                cache[directKey] = nil
            }
        }

        guard let spotifyTrackId, !spotifyTrackId.isEmpty else { return nil }
        if let cached = cache[spotifyTrackId] {
            return cached
        }

        do {
            let track: CardGenerationDebugTrackMetadataResponse = try await SupabaseManager.client
                .from("spotify_artist_tracks")
                .select("popularity,artist_spotify_id")
                .eq("track_id", value: spotifyTrackId)
                .single()
                .execute()
                .value

            let genres = try await artistGenres(artistSpotifyId: track.artistSpotifyId)
            let metadata = CardGenerationDebugTrackBadgeMetadata(
                popularity: track.popularity,
                genreIconName: CardGenerationDebugGenreTypeIconMapper.iconName(for: genres)
            )
            cache[spotifyTrackId] = metadata
            return metadata
        } catch {
            cache[spotifyTrackId] = nil
            return nil
        }
    }

    private func artistGenres(artistSpotifyId: String?) async throws -> [String] {
        guard let artistSpotifyId, !artistSpotifyId.isEmpty else { return [] }
        let response: CardGenerationDebugArtistGenresResponse = try await SupabaseManager.client
            .from("spotify_artists")
            .select("genres")
            .eq("spotify_id", value: artistSpotifyId)
            .single()
            .execute()
            .value
        return response.genres ?? []
    }

    private func trackPopularity(spotifyTrackId: String?) async throws -> Int? {
        guard let spotifyTrackId, !spotifyTrackId.isEmpty else { return nil }
        let response: CardGenerationDebugTrackPopularityResponse = try await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("popularity")
            .eq("track_id", value: spotifyTrackId)
            .single()
            .execute()
            .value
        return response.popularity
    }
}

private struct CardGenerationDebugTrackBadgeMetadata: Equatable {
    let popularity: Int?
    let genreIconName: String?
}

private struct CardGenerationDebugTrackMetadataResponse: Decodable {
    let popularity: Int?
    let artistSpotifyId: String?

    enum CodingKeys: String, CodingKey {
        case popularity
        case artistSpotifyId = "artist_spotify_id"
    }
}

private struct CardGenerationDebugTrackPopularityResponse: Decodable {
    let popularity: Int?
}

private struct CardGenerationDebugArtistGenresResponse: Decodable {
    let genres: [String]?
}

private enum CardGenerationDebugGenreTypeIconMapper {
    static func iconName(for genres: [String]) -> String? {
        for genre in genres {
            if let iconName = iconName(for: genre) {
                return iconName
            }
        }
        return "rock"
    }

    private static func iconName(for genre: String) -> String? {
        let normalized = genre
            .lowercased()
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }

        func includesAny(_ terms: [String]) -> Bool {
            terms.contains { normalized.contains($0) }
        }

        if includesAny(["ambient", "drone", "new age", "soundscape"]) { return "ambient" }
        if includesAny(["classical", "opera", "orchestra", "baroque", "romantic era", "choral", "piano"]) { return "classical" }
        if includesAny(["country", "americana", "bluegrass", "roots", "folk", "singer songwriter"]) { return "country" }
        if includesAny(["electronic", "edm", "house", "techno", "trance", "dubstep", "garage", "idm", "dance", "electro", "club", "bass", "synthwave", "vaporwave", "retrowave", "chillwave", "hyperpop", "glitchcore", "digicore"]) { return "electronic" }
        if includesAny(["hip hop", "rap", "trap", "grime", "boom bap", "cloud rap", "emo rap", "drill", "phonk"]) { return "hiphop" }
        if includesAny(["jazz", "bebop", "fusion", "bossa nova", "swing", "soul", "rnb", "r b", "rhythm and blues", "neo soul", "funk", "motown"]) { return "jazz" }
        if includesAny(["metal", "black metal", "death metal", "metalcore", "doom", "sludge"]) { return "metal" }
        if includesAny(["rock", "indie rock", "alt rock", "alternative", "grunge", "psychedelic", "garage rock", "punk", "hardcore", "post punk", "emo", "shoegaze"]) { return "rock" }
        if includesAny(["pop", "indie pop", "bedroom pop", "k pop", "j pop", "dance pop", "electropop", "dream pop", "noise pop", "art pop"]) { return "pop" }

        return nil
    }
}
#endif
