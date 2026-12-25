import Foundation

/// Thin async HTTP client mirroring the Android `ApiClient.kt` contract.
///
/// Grounded in the Paperclip API used by the native Android client
/// (`app/src/main/java/com/bu/paperclip/net/ApiClient.kt`). All endpoints are
/// relative to a configured base URL; requests carry `Accept: application/json`
/// and, when a bearer token is set and the request targets the same host, an
/// `Authorization: Bearer` header. 3xx responses to `/health` are used to
/// detect an auth proxy (e.g. Cloudflare Access) that intercepts calls before
/// Paperclip.
enum APIError: Error, Equatable, CustomStringConvertible {
    case authRequired(String)
    case http(Int, String, [String: Any]?)
    case network(String)
    case decoding(String)

    var description: String {
        switch self {
        case .authRequired(let msg): return "authRequired: \(msg)"
        case .http(let code, let msg, _): return "http(\(code)): \(msg)"
        case .network(let msg): return "network: \(msg)"
        case .decoding(let msg): return "decoding: \(msg)"
        }
    }
}

/// Authentication state, mirroring the Android `AuthState` enum.
enum AuthState: Equatable {
    case unknown, signedOut, signedIn
}

/// Configuration and shared state for API calls. Not thread-safe by design;
/// all mutations happen on the main actor via `SessionStore`.
actor APIClient {
    static let shared = APIClient()

    /// Base URL without trailing slash.
    var baseURL: String = ""
    /// Optional board API key (bearer) that replaces the cookie session for REST calls.
    var bearer: String? = nil

    var authState: AuthState = .unknown

    private let jsonDecoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private let jsonEncoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 60
        config.httpShouldUsePipelining = true
        self.session = URLSession(configuration: config)
    }

    /// Origin (scheme://host[:port]) derived from baseURL, used for the `Origin` header.
    var origin: String? {
        guard !baseURL.isEmpty, let url = URL(string: baseURL) else { return nil }
        let defaultPort = (url.scheme == "https") ? 443 : 80
        if url.port == defaultPort {
            return "\(url.scheme ?? "https")://\(url.host ?? "")"
        } else {
            return "\(url.scheme ?? "https")://\(url.host ?? ""):\(url.port ?? defaultPort)"
        }
    }

    func configure(url: String, token: String? = nil) {
        baseURL = url.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        bearer = token?.trimmingCharacters(in: .whitespacesAndNewlines)
        bearer = bearer.map { $0.isEmpty ? nil : $0 }
    }

    func markSignedIn() { authState = .signedIn }
    func markSignedOut() { authState = .signedOut }

    /// Resolve a path to an absolute URL under `/api`.
    func url(path: String, query: [String: String] = [:]) -> URL? {
        var base = baseURL
        if !base.hasPrefix("http://") && !base.hasPrefix("https://") {
            base = "https://\(base)"
        }
        guard var components = URLComponents(string: "\(base)/api\(path.hasPrefix("/") ? path : "/\(path)")") else {
            return nil
        }
        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        return components.url
    }

    /// Perform a JSON request and decode the response body as `T`.
    func request<T: Decodable>(
        method: String,
        path: String,
        query: [String: String] = [:],
        body: Encodable? = nil
    ) async throws -> T {
        guard !baseURL.isEmpty else {
            throw APIError.authRequired("No server configured")
        }
        guard let url = url(path: path, query: query) else {
            throw APIError.network("Invalid URL for path \(path)")
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if method != "GET" && method != "HEAD", let origin = origin {
            request.setValue(origin, forHTTPHeaderField: "Origin")
        }
        if let token = bearer, !baseURL.isEmpty,
           let host = URL(string: baseURL)?.host,
           url.host == host {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        if let body = body, method != "GET", method != "HEAD", method != "DELETE" {
            do {
                request.httpBody = try jsonEncoder.encode(body)
                request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            } catch {
                throw APIError.network("Failed to encode request body: \(error.localizedDescription)")
            }
        } else if method != "GET" && method != "HEAD" && method != "DELETE" {
            request.httpBody = "{}".data(using: .utf8)
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.network(error.localizedDescription)
        }

        return try handle(response: response, data: data)
    }

    private func handle<T: Decodable>(response: URLResponse, data: Data) throws -> T {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.network("Invalid response type")
        }
        let code = http.statusCode
        let text = String(data: data, encoding: .utf8) ?? ""

        // 3xx -> auth proxy / redirect to sign in
        if code >= 300 && code <= 399 {
            let location = http.value(forHTTPHeaderField: "Location") ?? ""
            let isCloudflare = location.contains("cloudflareaccess")
            markSignedOut()
            throw APIError.authRequired(isCloudflare ? "Access session expired" : "Redirected to sign in")
        }

        let contentType = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        let parsed: [String: Any]? = text.isBlank ? nil : (try? JSONSerialization.jsonObject(with: data) as? [String: Any])

        if code >= 200 && code <= 299 {
            if parsed == nil && !text.isBlank && contentType.contains("text/html") {
                markSignedOut()
                throw APIError.authRequired("Got web page instead of JSON")
            }
            if authState != .signedIn { markSignedIn() }
            do {
                return try jsonDecoder.decode(T.self, from: data)
            } catch {
                throw APIError.decoding(error.localizedDescription)
            }
        }

        let msg: String?
        if let obj = parsed {
            msg = (obj["error"] as? String) ?? (obj["message"] as? String)
        } else {
            msg = nil
        }
        let detail = msg ?? (code == 0 ? "Request failed" : "Request failed (code \(code))")
        let authMsg = detail.contains("Board authentication required")
            || detail.contains("Board access required")
            || detail.localizedCaseInsensitiveContains("unauthorized")
        if code == 401 || (code == 403 && authMsg) {
            markSignedOut()
            throw APIError.authRequired(detail)
        }
        throw APIError.http(code, detail, parsed)
    }

    // MARK: - Convenience verbs

    func get<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        try await request(method: "GET", path: path, query: query)
    }

    func post<T: Decodable>(_ path: String, body: Encodable? = nil, query: [String: String] = [:]) async throws -> T {
        try await request(method: "POST", path: path, query: query, body: body)
    }

    func patch<T: Decodable>(_ path: String, body: Encodable) async throws -> T {
        try await request(method: "PATCH", path: path, body: body)
    }

    func put<T: Decodable>(_ path: String, body: Encodable) async throws -> T {
        try await request(method: "PUT", path: path, body: body)
    }

    func delete(_ path: String, body: Encodable? = nil) async throws -> [String: Any] {
        guard !baseURL.isEmpty else { throw APIError.authRequired("No server configured") }
        guard let url = url(path: path) else { throw APIError.network("Invalid URL for path \(path)") }

        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let origin = origin { request.setValue(origin, forHTTPHeaderField: "Origin") }
        if let token = bearer, let host = URL(string: baseURL)?.host, url.host == host {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body = body {
            do {
                request.httpBody = try jsonEncoder.encode(body)
                request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            } catch {
                throw APIError.network("Failed to encode request body: \(error.localizedDescription)")
            }
        }

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.network(error.localizedDescription)
        }

        return try handleJSON(response: response, data: data)
    }

    private func handleJSON(response: URLResponse, data: Data) throws -> [String: Any] {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.network("Invalid response type")
        }
        let code = http.statusCode
        let text = String(data: data, encoding: .utf8) ?? ""

        if code >= 300 && code <= 399 {
            markSignedOut()
            throw APIError.authRequired("Redirected to sign in")
        }
        let parsed: [String: Any]? = text.isBlank ? nil : (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
        if code >= 200 && code <= 299 {
            if authState != .signedIn { markSignedIn() }
            return parsed ?? [:]
        }
        let msg = (parsed?["error"] as? String) ?? (parsed?["message"] as? String) ?? "Request failed (code \(code))"
        if code == 401 || msg.localizedCaseInsensitiveContains("unauthorized") {
            markSignedOut()
            throw APIError.authRequired(msg)
        }
        throw APIError.http(code, msg, parsed)
    }

    /// Probe the session; true when both the auth proxy (if any) and Paperclip accept the cookies.
    func checkSession() async -> Bool {
        do {
            let el: [String: AnyCodable] = try await get("/auth/get-session")
            let ok = el["user"] != nil
            if ok { markSignedIn() } else { markSignedOut() }
            return ok
        } catch is APIError {
            markSignedOut(); return false
        } catch {
            markSignedOut(); return false
        }
    }

    /// Detect an auth proxy host intercepting API calls before Paperclip.
    func gateHost() async -> String? {
        guard let url = url(path: "/health") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return nil }
            if codeInRange(http.statusCode, lo: 300, hi: 399) {
                let loc = http.value(forHTTPHeaderField: "Location") ?? ""
                return URL(string: loc)?.host ?? "gate sign-in page"
            }
            let ct = http.value(forHTTPHeaderField: "Content-Type") ?? ""
            if ct.contains("text/html") {
                return "gate sign-in page"
            }
            return nil
        } catch {
            return nil
        }
    }

    private func codeInRange(_ code: Int, lo: Int, hi: Int) -> Bool { code >= lo && code <= hi }
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
