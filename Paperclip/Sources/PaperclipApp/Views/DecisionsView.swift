import SwiftUI

/// Decisions desk: lists open decisions proposed by agents and lets the user
/// choose an option, which executes server-side effects.
struct DecisionsView: View {
    @EnvironmentObject var session: SessionStore

    @State private var decisions: [Decision] = []
    @State private var isLoading: Bool = false
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading decisions…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error {
                    ContentUnavailableView("Unable to load decisions",
                                           systemImage: "exclamationmark.triangle",
                                           description: Text(error))
                } else if decisions.isEmpty {
                    ContentUnavailableView("No decisions",
                                           systemImage: "checkmark.seal",
                                           description: Text("There are no pending decisions for you."))
                } else {
                    List(decisions) { decision in
                        NavigationLink(value: decision) {
                            DecisionRowView(decision: decision)
                        }
                    }
                    .navigationDestination(for: Decision.self) { decision in
                        DecisionDetailView(decision: decision)
                    }
                }
            }
            .navigationTitle("Decisions")
            .refreshable { await load() }
            .task { await load() }
        }
    }

    private func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            self.decisions = try await session.api.get("/decisions")
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Compact row summarizing a decision.
private struct DecisionRowView: View {
    let decision: Decision

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(decision.id.prefix(8))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.blue)
                Spacer()
                Text(decision.status)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(decisionStatusColor(decision.status).opacity(0.15))
                    .clipShape(Capsule())
            }
            Text(decision.title)
                .font(.body)
            if !decision.body.isEmpty {
                Text(decision.body)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            HStack(spacing: 8) {
                Text("\(decision.options.count) option\(decision.options.count == 1 ? "" : "s")")
                if let decidedAt = decision.decidedAt {
                    Text("· decided \(relativeTime(decidedAt))")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func decisionStatusColor(_ status: String) -> Color {
        switch status.lowercased() {
        case "decided": return .green
        case "open": return .blue
        case "expired": return .red
        default: return .secondary
        }
    }
}

/// Detail screen for a decision: pick an option to execute server-side effects.
struct DecisionDetailView: View {
    let decision: Decision

    @EnvironmentObject var session: SessionStore

    @State private var isDeciding: Bool = false
    @State private var decisionResult: String? = nil
    @State private var inputValues: [String: String] = [:]

    var body: some View {
        Form {
            Section {
                Text(decision.title)
                    .font(.title2.weight(.semibold))
                if !decision.body.isEmpty {
                    Text(decision.body)
                        .foregroundStyle(.secondary)
                }
                if let origin = decision.originIssueId {
                    Text("Related issue: \(origin)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Choose an option") {
                ForEach(decision.options) { option in
                    Button {
                        Task { await choose(option: option) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.label)
                                    .font(.body)
                                if let description = option.description, !description.isEmpty {
                                    Text(description)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isDeciding)
                }

                if decision.options.isEmpty {
                    Text("No options available")
                        .foregroundStyle(.secondary)
                        .italic()
                }

                if !inputValues.isEmpty || (decision.inputs ?? []).isNotEmpty {
                    ForEach(decision.inputs ?? []) { input in
                        TextField(input.placeholder ?? input.label, text: Binding(
                            get: { inputValues[input.id] ?? "" },
                            set: { inputValues[input.id] = $0 }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                }
            }

            if let decisionResult {
                Section("Result") {
                    Text(decisionResult)
                        .foregroundStyle(.green)
                }
            }
        }
        .navigationTitle("Decision")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(isDeciding)
        .overlay {
            if isDeciding {
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    ProgressView("Executing…")
                }
            }
        }
    }

    private func choose(option: DecisionOption) async {
        isDeciding = true
        defer { isDeciding = false }
        do {
            let result: [String: AnyCodable] = try await session.api.post(
                "/decisions/\(decision.id)/choose",
                body: ChooseDecisionRequest(optionId: option.id, inputValues: inputValues)
            )
            decisionResult = "Option “\(option.label)” chosen."
        } catch {
            decisionResult = "Failed: \(error.localizedDescription)"
        }
    }
}

// NOTE: `Decision.inputs` is `[DecisionInput]?`; the `inputValues` dictionary
// keys off `DecisionInput.id`. The `ForEach(decision.inputs ?? [])` above
// iterates `DecisionInput` elements which are `Identifiable` via `id`.

/// Request body for choosing a decision option.
private struct ChooseDecisionRequest: Encodable {
    var optionId: String
    var inputValues: [String: String]
}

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

struct DecisionsView_Previews: PreviewProvider {
    static var previews: some View {
        DecisionsView()
            .environmentObject(SessionStore())
    }
}
