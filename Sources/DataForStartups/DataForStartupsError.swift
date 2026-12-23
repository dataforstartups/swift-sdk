import Foundation

/// Typed errors thrown by `DataForStartupsClient`.
///
/// Security guarantee: no error case, message, or formatted description ever
/// contains an `Authorization` header value or API token.
public enum DataForStartupsError: Error, LocalizedError, Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    case authentication(message: String, code: String? = nil)
    case paymentRequired(message: String, checkoutURL: String?)
    case rateLimited(message: String, retryAfterSeconds: TimeInterval?)
    case notFound(message: String)
    case invalidRequest(message: String, code: String? = nil)
    case apiError(statusCode: Int, message: String, code: String? = nil)
    case transportError(message: String)
    case decodingError(message: String)

    public var errorDescription: String? {
        switch self {
        case .authentication(let message, let code):
            if let code = code, !code.isEmpty {
                return "Authentication error (\(code)): \(message)"
            }
            return "Authentication error: \(message)"
        case .paymentRequired(let message, let checkoutURL):
            if let checkoutURL = checkoutURL, !checkoutURL.isEmpty {
                return "Payment required: \(message) (checkout: \(checkoutURL))"
            }
            return "Payment required: \(message)"
        case .rateLimited(let message, let retryAfterSeconds):
            if let retryAfterSeconds = retryAfterSeconds {
                return "Rate limited (retry after \(retryAfterSeconds)s): \(message)"
            }
            return "Rate limited: \(message)"
        case .notFound(let message):
            return "Not found: \(message)"
        case .invalidRequest(let message, let code):
            if let code = code, !code.isEmpty {
                return "Invalid request (\(code)): \(message)"
            }
            return "Invalid request: \(message)"
        case .apiError(let statusCode, let message, let code):
            if let code = code, !code.isEmpty {
                return "API error \(statusCode) (\(code)): \(message)"
            }
            return "API error \(statusCode): \(message)"
        case .transportError(let message):
            return "Transport error: \(message)"
        case .decodingError(let message):
            return "Decoding error: \(message)"
        }
    }

    public var description: String {
        errorDescription ?? "DataForStartupsError"
    }

    public var debugDescription: String {
        description
    }
}

enum SecretRedactor {
    /// Removes any occurrence of the configured token and any `Authorization` / `Bearer`
    /// credential patterns from an error message so secrets can never leak into logs or exceptions.
    static func sanitize(_ text: String, token: String?) -> String {
        var sanitized = text
        if let token = token, !token.isEmpty {
            sanitized = sanitized.replacingOccurrences(of: token, with: "[REDACTED]")
        }
        // Redact "Authorization: Bearer ..." or "Authorization: ..." headers if echoed.
        if let authRegex = try? NSRegularExpression(
            pattern: "(?i)authorization\\s*:\\s*(?:bearer\\s+)?[^\\s,;\"'\\]}]+",
            options: []
        ) {
            let range = NSRange(sanitized.startIndex..<sanitized.endIndex, in: sanitized)
            sanitized = authRegex.stringByReplacingMatches(
                in: sanitized,
                options: [],
                range: range,
                withTemplate: "[REDACTED]"
            )
        }
        // Redact standalone "Bearer <token>" patterns if echoed.
        if let bearerRegex = try? NSRegularExpression(
            pattern: "(?i)bearer\\s+[A-Za-z0-9._~+/=-]{4,}",
            options: []
        ) {
            let range = NSRange(sanitized.startIndex..<sanitized.endIndex, in: sanitized)
            sanitized = bearerRegex.stringByReplacingMatches(
                in: sanitized,
                options: [],
                range: range,
                withTemplate: "Bearer [REDACTED]"
            )
        }
        return sanitized
    }
}
