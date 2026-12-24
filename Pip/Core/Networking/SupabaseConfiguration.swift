import Foundation
import Supabase

/// Reads the Supabase project from Info.plist, which Xcode fills in from
/// `Config/Secrets.xcconfig`.
struct SupabaseConfiguration: Equatable, Sendable {
    enum ConfigurationError: Error, Equatable {
        case incomplete
        case invalidURL
        /// A secret or service-role key was supplied. It bypasses row-level
        /// security and must never be inside an app.
        case privilegedKey
    }

    let url: URL
    let publishableKey: String

    init(url urlString: String, publishableKey: String) throws {
        guard !urlString.isEmpty, !publishableKey.isEmpty else { throw ConfigurationError.incomplete }
        guard let url = URL(string: urlString), url.host() != nil,
              url.scheme == "https" || url.scheme == "http" else {
            throw ConfigurationError.invalidURL
        }
        guard !Self.isPrivileged(publishableKey) else { throw ConfigurationError.privilegedKey }
        self.url = url
        self.publishableKey = publishableKey
    }

    /// `nil` when nothing is configured. Throws when the setup is wrong, so a
    /// mistake is noticed instead of silently disabling sync.
    static func fromBundle(_ bundle: Bundle = .main) throws -> SupabaseConfiguration? {
        let url = bundle.object(forInfoDictionaryKey: "SupabaseURL") as? String ?? ""
        let key = bundle.object(forInfoDictionaryKey: "SupabasePublishableKey") as? String ?? ""
        if url.isEmpty && key.isEmpty { return nil }
        return try SupabaseConfiguration(url: url, publishableKey: key)
    }

    private static func isPrivileged(_ key: String) -> Bool {
        if key.hasPrefix("sb_secret_") { return true }
        // Legacy keys are JWTs that name their role in the payload.
        let parts = key.split(separator: ".")
        guard parts.count == 3 else { return false }
        var base64 = parts[1]
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        return payload["role"] as? String == "service_role"
    }
}

extension SupabaseClient {
    convenience init(configuration: SupabaseConfiguration) {
        self.init(
            supabaseURL: configuration.url, supabaseKey: configuration.publishableKey,
            // Signing in uses codes and Apple, never links, so nothing has to be
            // remembered between asking and answering.
            options: SupabaseClientOptions(
                auth: .init(flowType: .implicit, emitLocalSessionAsInitialSession: true)))
    }
}
