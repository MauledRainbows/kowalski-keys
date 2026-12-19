// DictusCore/Sources/DictusCore/Kowalski/KowalskiHTTPClient.swift
// KOWALSKI: minimal async client for the ws01 server (Whisper + LLM).
import Foundation

/// A JSON response from the ws01 server.
public struct KowalskiHTTPResponse: Sendable {
    public let status: Int
    /// The response body as UTF-8 text (may be empty).
    public let body: String
}

/// Errors the client can produce. Carries enough detail for the persistent log
/// without ever carrying the request body (the user's dictation).
public enum KowalskiHTTPError: Error, CustomStringConvertible {
    /// The URL the user typed is not a valid absolute https:// URL.
    case invalidBaseURL
    /// No network path to the server at all (offline, DNS, refused).
    case transport
    /// The server answered with a non-2xx status.
    case http(Int)
    /// The body was not the JSON we expected.
    case badJSON

    public var description: String {
        switch self {
        case .invalidBaseURL: return "invalidBaseURL"
        case .transport: return "transport"
        case .http(let code): return "http\(code)"
        case .badJSON: return "badJSON"
        }
    }
}

/// A minimal async HTTP client for the ws01 server.
///
/// WHY so thin: the fork needs exactly two calls (transcribe, chat) and every
/// extra abstraction is a place for a Swift-syntax bug in a build we cannot
/// compile here. All URLs are https-only, and the token goes in the
/// Authorization header, never in a URL.
public struct KowalskiHTTPClient: Sendable {

    public init() {}

    /// Absolute URL built from the user's base URL and a path.
    /// The base is normalized: trailing slashes are stripped, and a missing
    /// scheme means "the user typed a bare host" — we add https:// so the
    /// Settings field can hold `host.tailnet.ts.net:8449` as well as the full URL.
    public static func url(base: String, path: String) -> URL? {
        var base = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if !base.isEmpty, !base.contains("://") {
            base = "https://" + base
        }
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else { return nil }
        guard let url = URL(string: base + path) else { return nil }
        guard url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    /// POST `jsonBody` to `base` + `path` and return the raw response.
    /// Throws `KowalskiHTTPError`; the caller decides what each error means.
    public func post(base: String,
                     path: String,
                     token: String,
                     jsonBody: Data) async throws -> KowalskiHTTPResponse {
        guard let url = Self.url(base: base, path: path) else {
            throw KowalskiHTTPError.invalidBaseURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = jsonBody

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            let body = String(data: data, encoding: .utf8) ?? ""
            guard (200..<300).contains(status) else { throw KowalskiHTTPError.http(status) }
            return KowalskiHTTPResponse(status: status, body: body)
        } catch let error as KowalskiHTTPError {
            throw error
        } catch {
            throw KowalskiHTTPError.transport
        }
    }

    /// `post` plus strict JSON decoding. Throws `.badJSON` when the body is not
    /// valid JSON of the expected type.
    public func postJSON<T: Decodable>(base: String,
                                       path: String,
                                       token: String,
                                       jsonBody: Data,
                                       as type: T.Type) async throws -> T {
        let response = try await post(base: base, path: path, token: token, jsonBody: jsonBody)
        do {
            return try JSONDecoder().decode(T.self, from: Data(response.body.utf8))
        } catch {
            throw KowalskiHTTPError.badJSON
        }
    }
}
