import SwiftUI

/// Dashboard shown after sign in: server health, key metrics, and the issue list.
struct DashboardView: View {
    @EnvironmentObject var session: SessionStore

    @State private var summary: DashboardSummary? = nil
    @State private var issues: [Issue] = []
    @State private var isLoading: Bool = false
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error {
                    ContentUnavailableView("Unable to load",
                                           systemImage: "exclamationmark.triangle",
                                           description: Text(error))
                } else {
                    dashboardContent
                }
            }
            .navigationTitle("Paperclip")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Text(session.baseUrl.isEmpty ? "No server" : session.baseUrl)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(role: .destructive) {
                        Task { await session.signOut() }
                    } label: {
                        Text("Sign out")
                    }
                }
            }
            .refreshable {
                await load()
            }
            .task { await load() }
        }
    }

    private var dashboardContent: some View {
        List {
            Section("Session") {
                if let user = session.user {
                    HStack {
                        Text("User")
                        Spacer()
                        Text(user.displayName).foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Email")
                        Spacer()
                        Text(user.email ?? "—")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Button(role: .destructive) {
                    Task { await session.signOut() }
                } label: {
                    Text("Sign out")
                }
            }

            Section("Issues") {
                if issues.isEmpty {
                    Text("No issues")
                        .foregroundStyle(.secondary)
                        .italic()
                } else {
                    ForEach(issues) { issue in
                        NavigationLink(value: issue) {
                            IssueRowView(issue: issue)
                        }
                    }
                }
            }

            if let summary = summary {
                Section("Summary") {
                    MetricRow(label: "Agents", value: "\(summary.agents.active + summary.agents.running)")
                    MetricRow(label: "Open tasks", value: "\(summary.tasks.open)")
                    MetricRow(label: "In progress", value: "\(summary.tasks.inProgress)")
                    MetricRow(label: "Blocked", value: "\(summary.tasks.blocked)")
                    MetricRow(label: "Month spend", value: formatCents(summary.costs.monthSpendCents))
                }
            }
        }
        .navigationDestination(for: Issue.self) { issue in
            IssueDetailView(issueId: issue.id)
        }
    }

    private func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            async let summary: DashboardSummary = try session.api.get("/dashboard")
            async let issueList: [Issue] = try session.api.get("/issues")
            self.summary = try await summary
            self.issues = try await issueList
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Single row rendering an issue in the dashboard list.
private struct IssueRowView: View {
    let issue: Issue

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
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
                .font(.body)
                .lineLimit(2)
            if let assignee = issue.assigneeUserId, !assignee.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "person.circle")
                        .foregroundStyle(.secondary)
                    Text(assignee)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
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

private struct MetricRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
        .font(.subheadline)
    }
}

/// Format cents as a currency string (best-effort, no Foundation.FormatStyle
/// dependency to keep the minimum deployment target flexible).
private func formatCents(_ cents: Int) -> String {
    let abs = abs(cents)
    let sign = cents < 0 ? "-" : ""
    return String(format: "%s$%d.%02d", sign, abs / 100, abs % 100)
}

struct DashboardView_Previews: PreviewProvider {
    static var previews: some View {
        DashboardView()
            .environmentObject(SessionStore())
    }
}
