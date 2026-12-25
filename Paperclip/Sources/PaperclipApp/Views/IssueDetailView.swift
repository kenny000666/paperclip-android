import SwiftUI

/// Detail screen for a single issue: title, status, assignee, description, and comments.
struct IssueDetailView: View {
    let issueId: String

    @EnvironmentObject var session: SessionStore

    @State private var issue: Issue? = nil
    @State private var comments: [IssueComment] = []
    @State private var newComment: String = ""
    @State private var isLoading: Bool = false
    @State private var error: String? = nil

    var body: some View {
        Group {
            if let issue = issue {
                detailContent(issue)
            } else if isLoading {
                ProgressView("Loading issue…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error {
                ContentUnavailableView("Unable to load issue",
                                       systemImage: "exclamationmark.triangle",
                                       description: Text(error))
            } else {
                EmptyView()
            }
        }
        .navigationTitle(issue?.title ?? "Issue")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: {}) {
                    Image(systemName: "ellipsis.circle")
                }
                .disabled(issue == nil)
            }
        }
        .refreshable { await load() }
        .task { await load() }
    }

    @ViewBuilder
    private func detailContent(_ issue: Issue) -> some View {
        List {
            Section {
                HStack {
                    Text(issue.ref)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                    Spacer()
                    Text(issue.status)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(statusColor(issue.status).opacity(0.15))
                        .clipShape(Capsule())
                }
                Text(issue.title)
                    .font(.title2.weight(.semibold))
                if let description = issue.description, !description.isEmpty {
                    Text(description)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    Label(issue.priority.capitalized, systemImage: "flag")
                    if let project = issue.project?.name {
                        Label(project, systemImage: "folder")
                    }
                    if let assignee = issue.assigneeUserId {
                        Label(assignee, systemImage: "person.circle")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section("Comments") {
                if comments.isEmpty {
                    Text("No comments yet")
                        .foregroundStyle(.secondary)
                        .italic()
                } else {
                    ForEach(comments) { comment in
                        CommentRow(comment: comment)
                    }
                }

                HStack(spacing: 8) {
                    TextField("Add a comment…", text: $newComment, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                    Button("Send") {
                        Task { await addComment() }
                    }
                    .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || issue == nil)
                }
                .padding(.vertical, 4)
            }
        }
        .listStyle(.insetGrouped)
    }

    private func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            async let issue: Issue = try session.api.get("/issues/\(issueId)")
            async let comments: [IssueComment] = try session.api.get("/issues/\(issueId)/comments")
            self.issue = try await issue
            self.comments = try await comments
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func addComment() async {
        let body = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, let issue = issue else { return }
        newComment = ""
        do {
            let comment: IssueComment = try await session.api.post(
                "/issues/\(issue.id)/comments",
                body: AddCommentRequest(body: body, clientRequestId: UUID().uuidString)
            )
            comments.append(comment)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func statusColor(_ status: String) -> Color {
        switch status.lowercased() {
        case "done": return .green
        case "in_progress", "running": return .blue
        case "blocked": return .red
        case "todo": return .orange
        default: return .secondary
        }
    }
}

/// A comment on an issue.
struct IssueComment: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var issueId: String = ""
    var authorType: String = "user"
    var authorAgentId: String? = nil
    var authorUserId: String? = nil
    var body: String = ""
    var createdAt: String? = nil
    var updatedAt: String? = nil
}

private struct CommentRow: View {
    let comment: IssueComment

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(comment.authorUserId ?? comment.authorAgentId ?? comment.authorType)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let createdAt = comment.createdAt {
                    Text(relativeTime(createdAt))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Text(comment.body)
                .font(.body)
        }
        .padding(.vertical, 4)
    }
}

private struct AddCommentRequest: Encodable {
    var body: String
    var clientRequestId: String
}

/// Best-effort relative time string from an ISO-8601 timestamp.
private func relativeTime(_ iso: String) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let date = formatter.date(from: iso) else { return iso }
    let interval = Date().timeIntervalSince(date)
    if interval < 60 { return "just now" }
    if interval < 3600 { return "\(Int(interval / 60))m ago" }
    if interval < 86400 { return "\(Int(interval / 3600))h ago" }
    return "\(Int(interval / 86400))d ago"
}

struct IssueDetailView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            IssueDetailView(issueId: "issue-1")
        }
        .environmentObject(SessionStore())
    }
}
