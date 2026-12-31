import Foundation

/// Async/await client for the DataForStartups REST API (`https://api.dataforstartups.io`).
public final class DataForStartupsClient: Sendable {
    public static let defaultBaseURL = URL(string: "https://api.dataforstartups.io")!
    public static let defaultMaxRetries = 2
    public static let defaultMaxRetryDelay: TimeInterval = 10.0
    public static let defaultBaseRetryDelay: TimeInterval = 0.25

    public let baseURL: URL
    public let maxRetries: Int
    public let maxRetryDelay: TimeInterval

    private let token: String?
    private let transport: any HTTPTransport
    private let baseRetryDelay: TimeInterval
    private let sleepFn: @Sendable (TimeInterval) async throws -> Void
    private let nowFn: @Sendable () -> Date

    private static let retryableStatusCodes: Set<Int> = [429, 502, 503, 504]

    /// Creates a new DataForStartups API client.
    ///
    /// - Parameters:
    ///   - token: Bearer token. If omitted or blank, falls back to `apiKey` and then environment
    ///     variables `DATAFORSTARTUPS_API_KEY`, `DFS_TOKEN`, and `DATAFORSTARTUPS_TOKEN`.
    ///   - apiKey: Alias for `token`.
    ///   - baseURL: API base URL. Defaults to `https://api.dataforstartups.io`.
    ///   - maxRetries: Maximum retry attempts for safe reads (`GET` and `/query`) on 429/502/503/504.
    ///     Defaults to `2`.
    ///   - maxRetryDelay: Maximum delay (in seconds) allowed when retrying. If `Retry-After` exceeds
    ///     this threshold, the client fails fast immediately. Defaults to `10.0`.
    ///   - transport: Injectable `HTTPTransport`. Defaults to `URLSessionHTTPTransport()`.
    public init(
        token: String? = nil,
        apiKey: String? = nil,
        baseURL: URL = DataForStartupsClient.defaultBaseURL,
        maxRetries: Int = DataForStartupsClient.defaultMaxRetries,
        maxRetryDelay: TimeInterval = DataForStartupsClient.defaultMaxRetryDelay,
        transport: any HTTPTransport = URLSessionHTTPTransport()
    ) {
        self.token = Self.resolveToken(
            token: token,
            apiKey: apiKey,
            environment: ProcessInfo.processInfo.environment
        )
        self.baseURL = Self.normalizeBaseURL(baseURL)
        self.maxRetries = max(0, maxRetries)
        self.maxRetryDelay = max(0, maxRetryDelay)
        self.baseRetryDelay = Self.defaultBaseRetryDelay
        self.transport = transport
        self.sleepFn = { try await Self.defaultSleep($0) }
        self.nowFn = { Date() }
    }

    init(
        token: String? = nil,
        apiKey: String? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        baseURL: URL = DataForStartupsClient.defaultBaseURL,
        maxRetries: Int = DataForStartupsClient.defaultMaxRetries,
        maxRetryDelay: TimeInterval = DataForStartupsClient.defaultMaxRetryDelay,
        baseRetryDelay: TimeInterval = DataForStartupsClient.defaultBaseRetryDelay,
        transport: any HTTPTransport = URLSessionHTTPTransport(),
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await DataForStartupsClient.defaultSleep($0) },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.token = Self.resolveToken(token: token, apiKey: apiKey, environment: environment)
        self.baseURL = Self.normalizeBaseURL(baseURL)
        self.maxRetries = max(0, maxRetries)
        self.maxRetryDelay = max(0, maxRetryDelay)
        self.baseRetryDelay = max(0, baseRetryDelay)
        self.transport = transport
        self.sleepFn = sleep
        self.nowFn = now
    }

    // MARK: - Datasets

    /// Lists all available datasets (`GET /v1/datasets`).
    public func listDatasets() async throws -> [DatasetSummary] {
        let response: DatasetListResponse = try await sendJSON(
            method: "GET",
            path: "/v1/datasets",
            requiresAuth: true,
            allowRetry: true
        )
        return response.datasets
    }

    /// Describes the schema and allowed filter values of a single dataset (`GET /v1/datasets/{dataset}`).
    public func describeDataset(_ dataset: String) async throws -> DatasetDescription {
        let encoded = encodePathSegment(dataset)
        return try await sendJSON(
            method: "GET",
            path: "/v1/datasets/\(encoded)",
            requiresAuth: true,
            allowRetry: true
        )
    }

    /// Queries a single page of rows from a dataset (`POST /v1/datasets/{dataset}/query`).
    public func queryDataset(
        _ dataset: String,
        request: QueryRequest = QueryRequest()
    ) async throws -> QueryResponse {
        try await queryDataset(dataset, request: request, as: [String: JSONValue].self)
    }

    /// Queries a single page of rows decoded into a caller-supplied `Decodable` type.
    public func queryDataset<Row: Decodable & Sendable>(
        _ dataset: String,
        request: QueryRequest = QueryRequest(),
        as rowType: Row.Type
    ) async throws -> TypedQueryResponse<Row> {
        let encoded = encodePathSegment(dataset)
        return try await sendJSON(
            method: "POST",
            path: "/v1/datasets/\(encoded)/query",
            body: request,
            requiresAuth: true,
            allowRetry: true
        )
    }

    /// Queries a single page of strongly-typed directory rows from a `directory` dataset.
    public func queryDirectories(
        _ dataset: String,
        request: QueryRequest = QueryRequest()
    ) async throws -> TypedQueryResponse<DirectoryRow> {
        try await queryDataset(dataset, request: request, as: DirectoryRow.self)
    }

    /// Iterates across all cursor-paginated pages of a dataset and returns all matching rows.
    ///
    /// Continues paging whenever `next_cursor` is non-empty and differs from the previous cursor,
    /// even if an intermediate page returns an empty `rows` array.
    ///
    /// - Throws: `QueryAllError<[String: JSONValue]>`, which has the rows of the pages before the
    ///   one that failed. This is also how a query ends when the rows of the month run out: its
    ///   `underlyingError` is then `.paymentRequired` with code `row_limit_reached`.
    public func queryAll(
        _ dataset: String,
        request: QueryRequest = QueryRequest()
    ) async throws -> [[String: JSONValue]] {
        try await queryAll(dataset, request: request, as: [String: JSONValue].self)
    }

    /// Iterates across all cursor-paginated pages of a dataset and decodes rows into `Row`.
    ///
    /// - Throws: `QueryAllError<Row>`, which has the rows of the pages before the one that failed.
    public func queryAll<Row: Decodable & Sendable>(
        _ dataset: String,
        request: QueryRequest = QueryRequest(),
        as rowType: Row.Type
    ) async throws -> [Row] {
        var allRows: [Row] = []
        var currentRequest = request
        var previousCursor = request.cursor

        while true {
            let page: TypedQueryResponse<Row>
            do {
                page = try await queryDataset(dataset, request: currentRequest, as: rowType)
            } catch {
                throw QueryAllError(rows: allRows, underlyingError: error)
            }
            allRows.append(contentsOf: page.rows)

            guard let nextCursor = page.nextCursor,
                  !nextCursor.isEmpty,
                  nextCursor != previousCursor else {
                break
            }

            previousCursor = nextCursor
            currentRequest.cursor = nextCursor
        }

        return allRows
    }

    // MARK: - Exports

    /// Creates a CSV or JSON export (`POST /v1/datasets/{dataset}/export`).
    ///
    /// The link works for 15 minutes and 3 downloads. Exports need a paid plan, and every row in
    /// the file counts against the month.
    ///
    /// Never automatically retried to avoid creating duplicate exports.
    public func exportDataset(
        _ dataset: String,
        request: ExportRequest
    ) async throws -> ExportResponse {
        let encoded = encodePathSegment(dataset)
        return try await sendJSON(
            method: "POST",
            path: "/v1/datasets/\(encoded)/export",
            body: request,
            requiresAuth: true,
            allowRetry: false
        )
    }

    /// Downloads a generated export (`GET /v1/exports/{exportId}`) as raw CSV or JSON text.
    ///
    /// Accepts either an export ID (e.g. `"9e5f1a20-..."`) or a full export URL returned by
    /// `exportDataset(_:request:)`.
    public func downloadExport(_ exportIdOrURL: String) async throws -> String {
        let url: URL
        if exportIdOrURL.hasPrefix("http://") || exportIdOrURL.hasPrefix("https://"),
           let parsed = URL(string: exportIdOrURL) {
            url = parsed
        } else {
            let encoded = encodePathSegment(exportIdOrURL)
            url = try makeURL(path: "/v1/exports/\(encoded)")
        }

        let response = try await executeWithRetry(
            method: "GET",
            url: url,
            bodyData: nil,
            requiresAuth: false,
            allowRetry: true
        )

        guard let text = String(data: response.body, encoding: .utf8) else {
            throw DataForStartupsError.decodingError(message: "Export payload is not valid UTF-8 text.")
        }
        return text
    }

    // MARK: - Authentication

    /// Returns enabled sign-in providers (`GET /v1/auth/providers`).
    public func getAuthProviders() async throws -> AuthProvidersResponse {
        try await sendJSON(
            method: "GET",
            path: "/v1/auth/providers",
            requiresAuth: false,
            allowRetry: true
        )
    }

    // MARK: - Internal Networking

    private func sendJSON<Response: Decodable>(
        method: String,
        path: String,
        requiresAuth: Bool,
        allowRetry: Bool
    ) async throws -> Response {
        let url = try makeURL(path: path)
        let response = try await executeWithRetry(
            method: method,
            url: url,
            bodyData: nil,
            requiresAuth: requiresAuth,
            allowRetry: allowRetry
        )
        return try decodeJSON(Response.self, from: response.body)
    }

    private func sendJSON<Body: Encodable, Response: Decodable>(
        method: String,
        path: String,
        body: Body,
        requiresAuth: Bool,
        allowRetry: Bool
    ) async throws -> Response {
        let url = try makeURL(path: path)
        let bodyData: Data
        do {
            bodyData = try JSONEncoder().encode(body)
        } catch {
            throw DataForStartupsError.invalidRequest(
                message: SecretRedactor.sanitize(
                    "Failed to encode request body: \(error.localizedDescription)",
                    token: token
                )
            )
        }

        let response = try await executeWithRetry(
            method: method,
            url: url,
            bodyData: bodyData,
            requiresAuth: requiresAuth,
            allowRetry: allowRetry
        )
        return try decodeJSON(Response.self, from: response.body)
    }

    private func executeWithRetry(
        method: String,
        url: URL,
        bodyData: Data?,
        requiresAuth: Bool,
        allowRetry: Bool
    ) async throws -> HTTPResponse {
        var headers: [String: String] = [
            "Accept": "application/json",
            "User-Agent": "dataforstartups-swift-sdk/0.2.0",
        ]

        if bodyData != nil {
            headers["Content-Type"] = "application/json"
        }

        if let token = token, !token.isEmpty {
            headers["Authorization"] = "Bearer \(token)"
        } else if requiresAuth {
            throw DataForStartupsError.authentication(
                message: "Missing API token. Provide a token or set DATAFORSTARTUPS_API_KEY, DFS_TOKEN, or DATAFORSTARTUPS_TOKEN.",
                code: "unauthorized"
            )
        }

        let request = HTTPRequest(
            method: method,
            url: url,
            headers: headers,
            body: bodyData
        )

        let maxAttempts = allowRetry ? (1 + maxRetries) : 1
        var attempt = 0

        while true {
            attempt += 1
            let response: HTTPResponse
            do {
                response = try await transport.send(request)
            } catch let sdkError as DataForStartupsError {
                throw sdkError
            } catch {
                let sanitized = SecretRedactor.sanitize(error.localizedDescription, token: token)
                throw DataForStartupsError.transportError(message: sanitized)
            }

            if (200..<300).contains(response.statusCode) {
                return response
            }

            let retryAfter = RetryAfterParser.parse(
                response.headerValue(for: "Retry-After"),
                now: nowFn()
            )
            let mappedError = mapError(response: response, retryAfterSeconds: retryAfter)

            let isRetryableStatus = Self.retryableStatusCodes.contains(response.statusCode)
            let hasAttemptsRemaining = allowRetry && attempt < maxAttempts

            guard isRetryableStatus && hasAttemptsRemaining else {
                throw mappedError
            }

            let delay: TimeInterval
            if let retryAfter = retryAfter {
                if retryAfter > maxRetryDelay {
                    // Fail fast rather than sleeping for a shorter capped duration and firing early.
                    throw mappedError
                }
                delay = retryAfter
            } else {
                let exponential = baseRetryDelay * pow(2.0, Double(attempt - 1))
                delay = min(exponential, maxRetryDelay)
            }

            if delay > 0 {
                try await sleepFn(delay)
            }
        }
    }

    private func mapError(
        response: HTTPResponse,
        retryAfterSeconds: TimeInterval?
    ) -> DataForStartupsError {
        let parsedBody = try? JSONDecoder().decode(APIErrorBody.self, from: response.body)
        let rawMessage: String
        if let message = parsedBody?.message, !message.isEmpty {
            rawMessage = message
        } else if let text = String(data: response.body, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty {
            rawMessage = text
        } else {
            rawMessage = "HTTP \(response.statusCode)"
        }

        let sanitizedMessage = SecretRedactor.sanitize(rawMessage, token: token)
        let code = parsedBody?.error

        switch response.statusCode {
        case 400:
            return .invalidRequest(message: sanitizedMessage, code: code)
        case 401, 403:
            return .authentication(message: sanitizedMessage, code: code)
        case 402:
            return .paymentRequired(
                message: sanitizedMessage,
                code: code,
                checkoutURL: parsedBody?.checkoutURL,
                resetsAt: parsedBody?.resetsAt
            )
        case 404:
            return .notFound(message: sanitizedMessage, code: code)
        case 429:
            return .rateLimited(message: sanitizedMessage, retryAfterSeconds: retryAfterSeconds, code: code)
        default:
            return .apiError(statusCode: response.statusCode, message: sanitizedMessage, code: code)
        }
    }

    private func decodeJSON<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            let sanitized = SecretRedactor.sanitize(error.localizedDescription, token: token)
            throw DataForStartupsError.decodingError(message: sanitized)
        }
    }

    private func makeURL(path: String) throws -> URL {
        let trimmedBase = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
        guard let url = URL(string: trimmedBase + normalizedPath) else {
            throw DataForStartupsError.invalidRequest(message: "Invalid request URL path: \(path)")
        }
        return url
    }

    private func encodePathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func normalizeBaseURL(_ url: URL) -> URL {
        let trimmed = url.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: trimmed) ?? url
    }

    private static func resolveToken(
        token: String?,
        apiKey: String?,
        environment: [String: String]
    ) -> String? {
        let candidates = [
            token,
            apiKey,
            environment["DATAFORSTARTUPS_API_KEY"],
            environment["DFS_TOKEN"],
            environment["DATAFORSTARTUPS_TOKEN"],
        ]
        for candidate in candidates {
            if let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }

    private static func defaultSleep(_ seconds: TimeInterval) async throws {
        let nanoseconds = UInt64(max(0, seconds) * 1_000_000_000)
        try await Task.sleep(nanoseconds: nanoseconds)
    }
}
