import Foundation

/// A Feature is a goal-aligned body of work that groups related issues.
///
/// Grounded in the Paperclip domain (Android `Goal`/`Project` concepts). Used by
/// the dashboard and decision screens to surface what a feature owns and its
/// progress.
struct Feature: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var description: String? = nil
    var status: String = "active"          // active, done, archived
    var priority: String = "medium"
    var projectId: String? = nil
    var goalId: String? = nil
    var ownerAgentId: String? = nil
    var createdAt: String? = nil
    var updatedAt: String? = nil

    /// Aggregate issue counts for this feature, populated by the dashboard.
    var openIssues: Int = 0
    var doneIssues: Int = 0
}

/// Dashboard summary, mirroring the Android `DashboardSummary` and the demo
/// server's `/api/dashboard` response.
struct DashboardSummary: Codable, Equatable, Sendable {
    var agents: DashboardAgents = DashboardAgents()
    var tasks: DashboardTasks = DashboardTasks()
    var costs: DashboardCosts = DashboardCosts()
    var pendingApprovals: Int = 0
    var budgets: DashboardBudgets = DashboardBudgets()
    var runActivity: [RunActivityDay] = []
}

struct DashboardAgents: Codable, Equatable, Sendable {
    var active: Int = 0
    var running: Int = 0
    var paused: Int = 0
    var error: Int = 0
}

struct DashboardTasks: Codable, Equatable, Sendable {
    var open: Int = 0
    var inProgress: Int = 0
    var blocked: Int = 0
    var done: Int = 0
}

struct DashboardCosts: Codable, Equatable, Sendable {
    var monthSpendCents: Int = 0
    var monthBudgetCents: Int = 0
    var monthUtilizationPercent: Double = 0.0
}

struct DashboardBudgets: Codable, Equatable, Sendable {
    var activeIncidents: Int = 0
    var pendingApprovals: Int = 0
    var pausedAgents: Int = 0
    var pausedProjects: Int = 0
}

struct RunActivityDay: Codable, Equatable, Sendable {
    var date: String = ""
    var succeeded: Int = 0
    var failed: Int = 0
    var recovered: Int = 0
    var other: Int = 0
    var total: Int = 0
}

/// A decision proposed by an agent (the Decisions desk). Choosing an option
/// executes server-side effects.
///
/// Mirrors the Android `Decision` / `DecisionOption` / `DecisionInput` models.
struct Decision: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var title: String = ""
    var body: String = ""
    var options: [DecisionOption] = []
    var inputs: [DecisionInput]? = nil
    var status: String = "open"            // open, decided, expired
    var executionStatus: String? = nil
    var chosenOptionId: String? = nil
    var decidedAt: String? = nil
    var expiresAt: String? = nil
    var originAgentId: String? = nil
    var originIssueId: String? = nil
    var originRunId: String? = nil
    var metadata: [String: AnyCodable]? = nil
    var createdAt: String? = nil
}

struct DecisionOption: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var label: String = ""
    var description: String? = nil
    var style: String? = nil
    var effects: [[String: AnyCodable]] = []
}

struct DecisionInput: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var label: String = ""
    var placeholder: String? = nil
    var required: Bool = false
    var maxLength: Int? = nil
}

/// An attention/desk item that needs the user's focus.
struct AttentionItem: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var sourceKind: String = ""
    var subject: AttentionSubject = AttentionSubject()
    var relatedIssue: AttentionSubject? = nil
    var whyNow: String? = nil
    var severity: String = "medium"
    var activityAt: String? = nil
    var createdAt: String? = nil
    var decisionVerbs: [AttentionVerb] = []
    var decideBy: String? = nil
}

struct AttentionSubject: Codable, Equatable, Sendable {
    var kind: String = ""
    var id: String = ""
    var title: String? = nil
    var identifier: String? = nil
    var status: String? = nil
    var href: String? = nil
}

struct AttentionVerb: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var label: String = ""
    var description: String? = nil
}

/// Type-erased wrapper so `Any` JSON values can be encoded/decoded in Codable
/// structures (e.g. decision `metadata`, option `effects`).
struct AnyCodable: Codable, Sendable {
    let value: Any

    init(_ value: Any) { self.value = value }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let str = try? container.decode(String.self, forKey: .value) { self.value = str; return }
        if let int = try? container.decode(Int.self, forKey: .value) { self.value = int; return }
        if let double = try? container.decode(Double.self, forKey: .value) { self.value = double; return }
        if let bool = try? container.decode(Bool.self, forKey: .value) { self.value = bool; return }
        if let arr = try? container.decode([AnyCodable].self, forKey: .value) {
            self.value = arr.map { $0.value }; return
        }
        if let dict = try? container.decode([String: AnyCodable].self, forKey: .value) {
            self.value = dict.mapValues { $0.value }; return
        }
        throw DecodingError.dataCorruptedError(
            in: container, debugDescription: "AnyCodable value cannot be decoded")
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch value {
        case let s as String: try container.encode(s, forKey: .value)
        case let i as Int: try container.encode(i, forKey: .value)
        case let d as Double: try container.encode(d, forKey: .value)
        case let b as Bool: try container.encode(b, forKey: .value)
        case let arr as [Any]: try container.encode(arr.map { AnyCodable($0) }, forKey: .value)
        case let dict as [String: Any]:
            try container.encode(dict.mapValues { AnyCodable($0) }, forKey: .value)
        default:
            throw EncodingError.invalidValue(value,
                EncodingError.Context(codingPath: encoder.codingPath, debugDescription: "AnyCodable value cannot be encoded"))
        }
    }

    private enum CodingKeys: String, CodingKey { case value }
}

extension AnyCodable: Equatable {
    static func == (lhs: AnyCodable, rhs: AnyCodable) -> Bool {
        switch (lhs.value, rhs.value) {
        case let (l as String, r as String): return l == r
        case let (l as Int, r as Int): return l == r
        case let (l as Double, r as Double): return l == r
        case let (l as Bool, r as Bool): return l == r
        case let (l as [Any], r as [Any]):
            return l.count == r.count && zip(l, r).allSatisfy { AnyCodable($0.0) == AnyCodable($0.1) }
        case let (l as [String: Any], r as [String: Any]):
            return l.count == r.count && l.allSatisfy { (k, v) in
                guard let rv = r[k] else { return false }
                return AnyCodable(v) == AnyCodable(rv)
            }
        default: return false
        }
    }
}
