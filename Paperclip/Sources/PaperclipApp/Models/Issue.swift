import Foundation

/// A Paperclip issue, mirroring the Android `Issue` data class.
///
/// Grounded in the demo-server issue payload and the Android `Issue` model. All
/// dates are ISO-8601 strings decoded via `APIClient`'s decoder. Optional fields
/// default to nil so the type stays resilient to payloads that omit them.
struct Issue: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var companyId: String = ""
    var identifier: String? = nil
    var issueNumber: Int? = nil
    var title: String = ""
    var description: String? = nil
    var status: String = "todo"
    var priority: String = "medium"
    var workMode: String? = nil
    var projectId: String? = nil
    var goalId: String? = nil
    var parentId: String? = nil
    var ancestors: [IssueSummaryRef]? = nil
    var assigneeAgentId: String? = nil
    var assigneeUserId: String? = nil
    var createdByAgentId: String? = nil
    var createdByUserId: String? = nil
    var executionRunId: String? = nil
    var startedAt: String? = nil
    var completedAt: String? = nil
    var createdAt: String? = nil
    var updatedAt: String? = nil
    var lastActivityAt: String? = nil
    var labels: [Label]? = nil
    var labelIds: [String]? = nil
    var blockedBy: [IssueSummaryRef]? = nil
    var blocks: [IssueSummaryRef]? = nil
    var documentSummaries: [DocumentSummary]? = nil
    var activeRun: ActiveRunRef? = nil
    var isUnreadForMe: Bool? = nil
    var archivedAt: String? = nil
    var liveDescendantCount: Int? = nil
    var project: ProjectRef? = nil
    var originKind: String? = nil

    /// Short display reference: identifier (e.g. `LUM-42`) or first 8 chars of id.
    var ref: String {
        identifier ?? String(id.prefix(8))
    }
}

/// Summary metadata for a linked document.
struct DocumentSummary: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var key: String = ""
    var title: String? = nil
    var latestRevisionNumber: Int? = nil
    var updatedAt: String? = nil
}

/// A reference to an active run on an issue.
struct ActiveRunRef: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var status: String = ""
    var agentId: String? = nil
    var startedAt: String? = nil
    var createdAt: String? = nil
}

/// Generic top-level API response wrapper used by endpoints that return a single
/// object inside an envelope (e.g. `{"issue": {...}}`). Most Paperclip endpoints
/// return the resource directly, so this is used selectively.
struct PaperclipAPIResponse<T: Codable>: Codable, Equatable, Sendable where T: Equatable {
    var ok: Bool = true
    var data: T? = nil
    var error: String? = nil

    enum CodingKeys: String, CodingKey {
        case ok, data, error
    }
}
