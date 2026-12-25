import Foundation

/// The signed-in user, mirroring the Android `SessionUser`.
///
/// Returned by `GET /auth/get-session` inside the `user` object.
struct User: Codable, Equatable, Sendable {
    var id: String
    var email: String?
    var name: String?
    var image: String?
}

extension User {
    /// Display label: name falls back to email, then to a generic fallback.
    var displayName: String {
        name ?? email ?? "User"
    }

    /// Initials avatar fallback (two letters).
    var initials: String {
        let parts = (name ?? email ?? "").components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        guard let first = parts.first, let last = parts.last, parts.count > 1 else {
            return String((name ?? email ?? "U").prefix(1)).uppercased()
        }
        return "\(String(first.prefix(1)))\(String(last.prefix(1)))".uppercased()
    }
}

/// A lightweight reference to an issue, used in lists and relations.
struct IssueSummaryRef: Codable, Equatable, Sendable {
    var id: String
    var identifier: String?
    var title: String?
    var status: String?
    var priority: String?
}

/// A project reference, used on the issue and dashboard.
struct ProjectRef: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var color: String?
}

/// A label applied to an issue.
struct Label: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var color: String?
}
