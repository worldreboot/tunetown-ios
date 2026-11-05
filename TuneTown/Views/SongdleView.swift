import SwiftUI

struct SongdleView: View {
    @StateObject private var viewModel = SongdleViewModel()
    
    private let feedbackColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if viewModel.isLoading && viewModel.attempts.isEmpty {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        header
                        clueStrip
                        searchSection
                        attemptsGrid
                        revealSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
            }
        }
        .navigationTitle("Albumdle")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.load()
        }
    }
    
    private var header: some View {
        VStack(spacing: 8) {
            Text("Albumdle")
                .font(.monumentExtended(size: 34))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            
            Text(subtitle)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.65))
        }
        .padding(.top, 16)
    }
    
    private var subtitle: String {
        switch viewModel.status {
        case .playing:
            return "\(viewModel.attemptsRemaining) guesses left"
        case .won:
            return "Solved in \(viewModel.attempts.count) guesses"
        case .lost:
            return "Today's album revealed"
        }
    }
    
    private var clueStrip: some View {
        HStack(spacing: 10) {
            clueCard(title: "Avg BPM", value: viewModel.clues.tempo.map { "\(Int($0.rounded()))" } ?? "--", systemImage: "metronome")
            coverClue
            clueCard(title: "Initials", value: viewModel.clues.initials ?? "--", systemImage: "textformat.abc")
        }
    }
    
    private var coverClue: some View {
        VStack(spacing: 8) {
            Text("Cover")
                .font(.caption2.weight(.bold))
                .foregroundColor(.white.opacity(0.55))
            
            if let urlString = viewModel.clues.coverUrl, let url = URL(string: urlString) {
                CachedAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .blur(radius: viewModel.status == .playing ? 8 : 0)
                } placeholder: {
                    Image(systemName: "square.stack.3d.up.slash")
                        .font(.title2)
                        .foregroundColor(.white.opacity(0.45))
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                Image(systemName: "lock.fill")
                    .font(.title2)
                    .foregroundColor(.white.opacity(0.45))
                    .frame(width: 48, height: 48)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
    
    private func clueCard(title: String, value: String, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundColor(.white.opacity(0.55))
            
            Image(systemName: value == "--" ? "lock.fill" : systemImage)
                .font(.title3)
                .foregroundColor(.white.opacity(0.85))
            
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
    
    private var searchSection: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.white.opacity(0.55))
                
                TextField("Search albums or artists", text: Binding(
                    get: { viewModel.searchText },
                    set: { viewModel.updateSearchText($0) }
                ))
                .foregroundColor(.white)
                .disabled(viewModel.status != .playing)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                
                if !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.updateSearchText("")
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.white.opacity(0.45))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            
            if !viewModel.searchResults.isEmpty {
                VStack(spacing: 0) {
                    ForEach(viewModel.searchResults) { track in
                        Button {
                            viewModel.select(track)
                        } label: {
                            HStack(spacing: 12) {
                                coverImage(track.coverUrl, size: 40)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(track.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(track.artistName)
                                        .font(.system(size: 12))
                                        .foregroundColor(.white.opacity(0.6))
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            
            Button {
                Task {
                    await viewModel.submitGuess()
                }
            } label: {
                HStack {
                    if viewModel.isSubmitting {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    } else {
                        Image(systemName: "paperplane.fill")
                        Text("Guess")
                            .font(.monumentExtended(size: 15))
                    }
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(viewModel.canSubmit ? Color(red: 127/255, green: 108/255, blue: 255/255) : Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(!viewModel.canSubmit)
            
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.55))
                    .multilineTextAlignment(.center)
            }
        }
    }
    
    private var attemptsGrid: some View {
        VStack(spacing: 8) {
            ForEach(displayedAttempts) { attempt in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        coverImage(attempt.guess.coverUrl, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(attempt.guess.title)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(attempt.guess.artistName)
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.6))
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    
                    LazyVGrid(columns: feedbackColumns, spacing: 6) {
                        feedbackCell("Artist", attempt.feedback.artist.status, text: shortText(attempt.feedback.artist.value), index: 0)
                        feedbackCell("Genre", attempt.feedback.genre.status, text: shortText(attempt.feedback.genre.value), index: 1)
                        feedbackCell(
                            "Country",
                            attempt.feedback.country?.status ?? .unknown,
                            text: countryText(code: attempt.guess.artistCountryCode, name: attempt.feedback.country?.value),
                            index: 2
                        )
                        feedbackCell("Type", attempt.feedback.artistType?.status ?? .unknown, text: shortText(attempt.feedback.artistType?.value), index: 3)
                        feedbackCell("Year", attempt.feedback.year.status, text: yearText(attempt.feedback.year), index: 4)
                        feedbackCell("Avg BPM", attempt.feedback.tempo.status, text: numberText(attempt.feedback.tempo.value, direction: attempt.feedback.tempo.direction), index: 5)
                        feedbackCell(
                            "Popularity",
                            attempt.feedback.popularity?.status ?? .unknown,
                            text: numberText(attempt.feedback.popularity?.value, direction: attempt.feedback.popularity?.direction),
                            index: 6
                        )
                        feedbackCell(
                            "Tracks",
                            attempt.feedback.trackCount?.status ?? .unknown,
                            text: numberText(attempt.feedback.trackCount?.value, direction: attempt.feedback.trackCount?.direction),
                            index: 7
                        )
                        feedbackCell("Label", attempt.feedback.label?.status ?? .unknown, text: shortText(attempt.feedback.label?.value), index: 8)
                        feedbackCell("Length", attempt.feedback.duration.status, text: durationText(attempt.feedback.duration), index: 9)
                    }
                }
                .padding(10)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }
    
    private var displayedAttempts: [SongdleAttempt] {
        viewModel.attempts.sorted { $0.attemptNumber > $1.attemptNumber }
    }
    
    @ViewBuilder
    private var revealSection: some View {
        if let reveal = viewModel.reveal {
            VStack(spacing: 12) {
                coverImage(reveal.coverUrl, size: 120)
                Text(reveal.title)
                    .font(.monumentExtended(size: 22))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Text("\(reveal.artistName) - \(reveal.albumTitle)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                
                if let previewUrl = reveal.previewUrl, let url = URL(string: previewUrl) {
                    Button {
                        UIApplication.shared.open(url)
                    } label: {
                        HStack {
                            Image(systemName: "play.fill")
                            Text("Listen")
                                .font(.monumentExtended(size: 14))
                        }
                        .foregroundColor(.black)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 28)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }
    
    private func feedbackCell(_ label: String, _ status: SongdleCellStatus, text: String, index: Int) -> some View {
        SongdleFeedbackCell(
            label: label,
            text: text,
            color: color(for: status),
            delay: Double(index) * 0.075
        )
    }
    
    private func coverImage(_ urlString: String?, size: CGFloat) -> some View {
        Group {
            if let urlString, let url = URL(string: urlString) {
                CachedAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.white.opacity(0.08)
                }
            } else {
                Color.white.opacity(0.08)
                    .overlay(
                        Image(systemName: "music.note")
                            .foregroundColor(.white.opacity(0.45))
                    )
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    
    private func color(for status: SongdleCellStatus) -> Color {
        switch status {
        case .correct:
            return Color(red: 0.1, green: 0.55, blue: 0.28)
        case .partial:
            return Color(red: 0.78, green: 0.58, blue: 0.12)
        case .miss:
            return Color(red: 0.35, green: 0.12, blue: 0.18)
        case .unknown:
            return Color.white.opacity(0.14)
        }
    }
    
    private func shortText(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return "--" }
        return value
    }
    
    private func yearText(_ feedback: SongdleFeedbackYear) -> String {
        guard let value = feedback.value else { return "--" }
        let arrow = arrowText(feedback.direction)
        let decade = feedback.sameDecade == true && feedback.status != .correct ? "*" : ""
        return "\(value)\(arrow)\(decade)"
    }
    
    private func numberText(_ value: Double?, direction: SongdleDirection?) -> String {
        guard let value else { return "--" }
        return "\(Int(value.rounded()))\(arrowText(direction))"
    }
    
    private func durationText(_ feedback: SongdleFeedbackNumber) -> String {
        guard let value = feedback.value else { return "--" }
        let seconds = Int(value.rounded())
        return "\(seconds / 60):\(String(format: "%02d", seconds % 60))\(arrowText(feedback.direction))"
    }
    
    private func countryText(code: String?, name: String?) -> String {
        let flag = flagEmoji(for: code)
        let displayName = shortText(name)
        
        if let flag {
            return displayName == "--" ? flag : "\(flag)\n\(displayName)"
        }
        
        return displayName
    }
    
    private func flagEmoji(for countryCode: String?) -> String? {
        guard let countryCode = countryCode?.uppercased(), countryCode.count == 2 else { return nil }
        
        let scalars = countryCode.unicodeScalars.compactMap { scalar -> UnicodeScalar? in
            let ascii = scalar.value
            guard ascii >= 65, ascii <= 90 else { return nil }
            return UnicodeScalar(127397 + Int(ascii))
        }
        
        guard scalars.count == 2 else { return nil }
        return String(String.UnicodeScalarView(scalars))
    }
    
    private func arrowText(_ direction: SongdleDirection?) -> String {
        switch direction {
        case .higher:
            return " ↑"
        case .lower:
            return " ↓"
        case .none:
            return ""
        }
    }
}

#Preview {
    NavigationView {
        SongdleView()
    }
}

private struct SongdleFeedbackCell: View {
    let label: String
    let text: String
    let color: Color
    let delay: Double
    
    @State private var isVisible = false
    
    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(.white.opacity(0.68))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            
            Text(text)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.55)
                .multilineTextAlignment(.center)
        }
        .frame(minHeight: 54)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 3)
        .padding(.vertical, 6)
        .background(color)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .opacity(isVisible ? 1 : 0)
        .offset(y: isVisible ? 0 : 8)
        .scaleEffect(isVisible ? 1 : 0.96)
        .onAppear {
            isVisible = false
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.easeOut(duration: 0.24)) {
                    isVisible = true
                }
            }
        }
    }
}
