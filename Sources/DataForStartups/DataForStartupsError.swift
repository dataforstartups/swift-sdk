import Foundation

/// Typed errors thrown by `DataForStartupsClient`.
///
/// `code` is the code the API sent, as is. The API can add new ones.
///
/// Security guarantee: no error case, message, or formatted description ever
/// contains an `Authorization` header value or API token.
public enum DataForStartupsError: Error, LocalizedError, Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    case authentication(message: String, code: String? = nil)
    /// HTTP 402. `code` says which one it is:
    /// - `payment_required`: the Free plan does not include this.
    /// - `row_limit_reached`: the rows of this month are used up, or an export has more rows
    ///   than are left. `resetsAt` (ISO 8601) says when new ones come.
    ///
    /// `checkoutURL` is where to upgrade. It is `nil` when a bigger plan does not help.
    case paymentRequired(message: String, code: String?, checkoutURL: String?, resetsAt: String?)
    case rateLimited(message: String, retryAfterSeconds: TimeInterval?, code: String? = nil)
    case notFound(message: String, code: String? = nil)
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
        case .paymentRequired(let message, let code, let checkoutURL, _):
            var text = "Payment required"
            if let code = code, !code.isEmpty {
                text += " (\(code))"
            }
            text += ": \(message)"
            if let checkoutURL = checkoutURL, !checkoutURL.isEmpty {
                text += " (checkout: \(checkoutURL))"
            }
            return text
        case .rateLimited(let message, let retryAfterSeconds, _):
            if let retryAfterSeconds = retryAfterSeconds {
                return "Rate limited (retry after \(retryAfterSeconds)s): \(message)"
            }
            return "Rate limited: \(message)"
        case .notFound(let message, _):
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

/// Thrown by `queryAll` when a page fails.
///
/// `rows` has every row of the pages before it. They count against the month, so use them
/// before you handle `underlyingError`.
public struct QueryAllError<Row: Sendable>: Error, LocalizedError, CustomStringConvertible {
    public let rows: [Row]
    /// A `DataForStartupsError`, or a `CancellationError` when the task was cancelled between
    /// two tries.
    public let underlyingError: any Error

    public init(rows: [Row], underlyingError: any Error) {
        self.rows = rows
        self.underlyingError = underlyingError
    }

    public var errorDescription: String? {
        "Stopped after \(rows.count) rows: \(underlyingError.localizedDescription)"
    }

    public var description: String {
        errorDescription ?? "QueryAllError"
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
