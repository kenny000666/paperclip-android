import XCTest
@testable import PaperclipApp

final class PaperclipTests: XCTestCase {

    // MARK: - Issue decoding

    func testIssueDecodesFromSnakeCasePayload() throws {
        let json = """
        {
          "id": "issue-42",
          "identifier": "LUM-42",
          "issue_number": 42,
          "title": "Fix the login flow",
          "description": "Users cannot sign in after a gateway redirect.",
          "status": "in_progress",
          "priority": "high",
          "project": { "id": "proj-1", "name": "orbit-web", "color": "#7c3aed" },
          "assignee_user_id": "user-alex",
          "created_at": "2026-12-20T10:15:30Z",
          "updated_at": "2026-12-21T09:00:00Z",
          "labels": [
            { "id": "lbl-1", "name": "bug", "color": "#ef4444" }
          ]
        }
        """.data(using: .utf8)!

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601

        let issue = try decoder.decode(Issue.self, from: json)

        XCTAssertEqual(issue.id, "issue-42")
        XCTAssertEqual(issue.identifier, "LUM-42")
        XCTAssertEqual(issue.issueNumber, 42)
        XCTAssertEqual(issue.title, "Fix the login flow")
        XCTAssertEqual(issue.status, "in_progress")
        XCTAssertEqual(issue.priority, "high")
        XCTAssertEqual(issue.ref, "LUM-42")
        XCTAssertEqual(issue.project?.name, "orbit-web")
        XCTAssertEqual(issue.assigneeUserId, "user-alex")
        XCTAssertEqual(issue.labels?.first?.name, "bug")
    }

    func testIssueRefFallsBackToIdPrefix() {
        var issue = Issue(id: "abcdef1234567890", title: "No identifier")
        XCTAssertEqual(issue.ref, "abcdef12")

        issue.identifier = "LUM-99"
        XCTAssertEqual(issue.ref, "LUM-99")
    }

    func testIssueDecodesWithMissingOptionalFields() throws {
        let json = """
        { "id": "issue-minimal", "title": "Minimal" }
        """.data(using: .utf8)!

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let issue = try decoder.decode(Issue.self, from: json)

        XCTAssertEqual(issue.id, "issue-minimal")
        XCTAssertEqual(issue.title, "Minimal")
        XCTAssertEqual(issue.status, "todo")
        XCTAssertEqual(issue.priority, "medium")
        XCTAssertNil(issue.identifier)
    }

    // MARK: - User

    func testUserDisplayNamePrefersName() {
        let user = User(id: "u1", email: "alex@example.com", name: "Alex Rivera", image: nil)
        XCTAssertEqual(user.displayName, "Alex Rivera")
    }

    func testUserDisplayNameFallsBackToEmail() {
        let user = User(id: "u2", email: "sam@example.com", name: nil, image: nil)
        XCTAssertEqual(user.displayName, "sam@example.com")
    }

    func testUserInitials() {
        let user = User(id: "u3", email: "alex@example.com", name: "Alex Rivera", image: nil)
        XCTAssertEqual(user.initials, "AR")
    }

    // MARK: - Dashboard summary

    func testDashboardSummaryDecodes() throws {
        let json = """
        {
          "agents": { "active": 2, "running": 1, "paused": 1, "error": 0 },
          "tasks": { "open": 10, "in_progress": 3, "blocked": 1, "done": 6 },
          "costs": { "month_spend_cents": 21840, "month_budget_cents": 60000, "month_utilization_percent": 36.4 },
          "pending_approvals": 2,
          "run_activity": [
            { "date": "2026-12-10", "succeeded": 5, "failed": 0, "recovered": 0, "other": 1, "total": 6 }
          ]
        }
        """.data(using: .utf8)!

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let summary = try decoder.decode(DashboardSummary.self, from: json)

        XCTAssertEqual(summary.agents.active, 2)
        XCTAssertEqual(summary.agents.running, 1)
        XCTAssertEqual(summary.tasks.open, 10)
        XCTAssertEqual(summary.costs.monthSpendCents, 21840)
        XCTAssertEqual(summary.costs.monthUtilizationPercent, 36.4)
        XCTAssertEqual(summary.runActivity.first?.date, "2026-12-10")
    }

    // MARK: - Feature

    func testFeatureDecodesAndCounts() {
        var feature = Feature(id: "f1", title: "Orbit 2.0", openIssues: 5, doneIssues: 12)
        XCTAssertEqual(feature.title, "Orbit 2.0")
        XCTAssertEqual(feature.openIssues, 5)
        XCTAssertEqual(feature.doneIssues, 12)
    }

    // MARK: - Decision

    func testDecisionDecodesWithOptions() throws {
        let json = """
        {
          "id": "dec-1",
          "title": "Roll out v2 to mobile?",
          "body": "Option A deploys to 100%, option B stages first.",
          "status": "open",
          "options": [
            { "id": "opt-a", "label": "Full rollout", "style": "primary" },
            { "id": "opt-b", "label": "Staged rollout" }
          ],
          "created_at": "2026-12-21T08:00:00Z"
        }
        """.data(using: .utf8)!

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let decision = try decoder.decode(Decision.self, from: json)

        XCTAssertEqual(decision.id, "dec-1")
        XCTAssertEqual(decision.status, "open")
        XCTAssertEqual(decision.options.count, 2)
        XCTAssertEqual(decision.options[0].label, "Full rollout")
        XCTAssertEqual(decision.options[0].style, "primary")
    }

    // MARK: - APIError

    func testAPIErrorDescriptions() {
        XCTAssertEqual(APIError.authRequired("no server").description, "authRequired: no server")
        XCTAssertEqual(APIError.http(401, "unauthorized", nil).description, "http(401): unauthorized")
        XCTAssertEqual(APIError.network("timeout").description, "network: timeout")
        XCTAssertEqual(APIError.decoding("bad json").description, "decoding: bad json")
    }

    func testAPIErrorEquatable() {
        XCTAssertEqual(APIError.http(401, "x", nil), APIError.http(401, "x", nil))
        XCTAssertNotEqual(APIError.http(401, "x", nil), APIError.http(403, "x", nil))
    }

    // MARK: - AnyCodable

    func testAnyCodableRoundTrip() throws {
        let dict: [String: AnyCodable] = [
            "name": AnyCodable("Paperclip"),
            "count": AnyCodable(42),
            "active": AnyCodable(true),
            "nested": AnyCodable(["key": AnyCodable("value")]),
        ]
        let encoded = try JSONEncoder().encode(dict)
        let decoded = try JSONDecoder().decode([String: AnyCodable].self, from: encoded)

        guard case let .some(name)? = decoded["name"]?.value as? String else {
            return XCTFail("decoded name missing")
        }
        XCTAssertEqual(name, "Paperclip")
        XCTAssertEqual(decoded["count"]?.value as? Int, 42)
        XCTAssertEqual(decoded["active"]?.value as? Bool, true)
    }
}
