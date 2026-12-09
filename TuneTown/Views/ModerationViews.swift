import SwiftUI

/// Something a player chose to report or block from a menu.
struct ModerationTarget: Identifiable, Equatable {
    let id = UUID()
    let contentType: ModerationService.ContentType
    let contentId: String
    let userId: String
    let username: String?

    var displayName: String {
        if let username, !username.isEmpty { return "@\(username)" }
        return "this player"
    }
}

/// Report (pick a reason) and Block (confirm) flows shared by trade cards and profiles.
private struct ModerationActionsModifier: ViewModifier {
    @Binding var reportTarget: ModerationTarget?
    @Binding var blockTarget: ModerationTarget?
    var onBlocked: ((String) -> Void)?

    @State private var resultMessage: String?
    @State private var pendingReport: ModerationTarget?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Why are you reporting \(reportTarget?.displayName ?? "this")?",
                isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } }),
                titleVisibility: .visible,
                presenting: reportTarget
            ) { target in
                ForEach(ModerationService.reasons, id: \.self) { reason in
                    Button(reason) { Task { await send(target, reason: reason) } }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Reports are anonymous. Our team reviews them and removes anything that breaks our rules.")
            }
            .alert(
                "Block \(blockTarget?.displayName ?? "player")?",
                isPresented: Binding(get: { blockTarget != nil }, set: { if !$0 { blockTarget = nil } }),
                presenting: blockTarget
            ) { target in
                Button("Block", role: .destructive) { Task { await block(target) } }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("You won't see each other's profiles or trade listings. You can unblock them in Settings > Blocked users.")
            }
            .alert(
                "Thanks",
                isPresented: Binding(get: { resultMessage != nil }, set: { if !$0 { resultMessage = nil } })
            ) {
                if let target = pendingReport {
                    Button("Block \(target.displayName)", role: .destructive) {
                        pendingReport = nil
                        Task { await block(target) }
                    }
                }
                Button("OK", role: .cancel) { pendingReport = nil }
            } message: {
                Text(resultMessage ?? "")
            }
    }

    @MainActor
    private func send(_ target: ModerationTarget, reason: String) async {
        do {
            try await ModerationService.shared.report(
                target.contentType,
                contentId: target.contentId,
                reportedUserId: target.userId,
                reason: reason
            )
            pendingReport = target
            resultMessage = "Your report was sent. You can also block this player so you no longer see each other."
        } catch {
            print("❌ [Moderation] Report failed: \(error)")
            pendingReport = nil
            resultMessage = "We couldn't send your report. Please check your connection and try again."
        }
    }

    @MainActor
    private func block(_ target: ModerationTarget) async {
        do {
            try await ModerationService.shared.block(target.userId, username: target.username)
            onBlocked?(target.userId)
        } catch {
            print("❌ [Moderation] Block failed: \(error)")
            pendingReport = nil
            resultMessage = "We couldn't block \(target.displayName). Please try again."
        }
    }
}

extension View {
    /// Adds the report-reason picker and block confirmation for the given targets.
    func moderationActions(
        report: Binding<ModerationTarget?>,
        block: Binding<ModerationTarget?>,
        onBlocked: ((String) -> Void)? = nil
    ) -> some View {
        modifier(ModerationActionsModifier(reportTarget: report, blockTarget: block, onBlocked: onBlocked))
    }
}

/// Settings > Blocked users: everyone the player has blocked, with Unblock.
struct BlockedUsersView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var users: [ModerationService.BlockedUser] = []
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var unblockingId: String?

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()

                if isLoading {
                    ProgressView().tint(.white)
                } else if loadFailed {
                    message("Couldn't load your blocked list.", detail: "Check your connection and try again.")
                } else if users.isEmpty {
                    message("No blocked users", detail: "Block someone from their profile or a trade listing and they'll show up here.")
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(users) { user in row(user) }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle("Blocked users")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await load() }
    }

    private func row(_ user: ModerationService.BlockedUser) -> some View {
        HStack(spacing: 12) {
            CachedAsyncImage(url: URL(string: user.avatarUrl ?? "")) { phase in
                if case .success(let image) = phase {
                    image.resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "person.circle.fill")
                        .resizable()
                        .foregroundColor(.gray)
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Text(user.username.map { "@\($0)" } ?? "Blocked player")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white)
                .lineLimit(1)

            Spacer()

            Button {
                Task { await unblock(user) }
            } label: {
                if unblockingId == user.id {
                    ProgressView().tint(.white).frame(width: 72)
                } else {
                    Text("Unblock")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.15))
                        .clipShape(Capsule())
                }
            }
            .buttonStyle(.plain)
            .disabled(unblockingId != nil)
        }
        .padding(12)
        .background(Color(red: 26/255, green: 26/255, blue: 26/255))
        .cornerRadius(12)
    }

    private func message(_ title: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "nosign")
                .font(.system(size: 32))
                .foregroundColor(.gray)
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
            Text(detail)
                .font(.system(size: 14))
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
        }
        .padding(32)
    }

    @MainActor
    private func load() async {
        do {
            users = try await ModerationService.shared.blockedUsers()
            loadFailed = false
        } catch {
            print("❌ [Moderation] Failed to load blocked users: \(error)")
            loadFailed = true
        }
        isLoading = false
    }

    @MainActor
    private func unblock(_ user: ModerationService.BlockedUser) async {
        unblockingId = user.id
        defer { unblockingId = nil }
        do {
            try await ModerationService.shared.unblock(user.id)
            users.removeAll { $0.id == user.id }
        } catch {
            print("❌ [Moderation] Unblock failed: \(error)")
        }
    }
}
