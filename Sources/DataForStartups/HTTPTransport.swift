import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// HTTP request representation passed to `HTTPTransport`.
public struct HTTPRequest: Sendable, Equatable {
    public let method: String
    public let url: URL
    public let headers: [String: String]
    public let body: Data?

    public init(
        method: String,
        url: URL,
        headers: [String: String] = [:],
        body: Data? = nil
    ) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
    }
}

/// HTTP response representation returned by `HTTPTransport`.
public struct HTTPResponse: Sendable, Equatable {
    public let statusCode: Int
    public let headers: [String: String]
    public let body: Data

    public init(
        statusCode: Int,
        headers: [String: String] = [:],
        body: Data = Data()
    ) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    /// Case-insensitive header lookup.
    public func headerValue(for name: String) -> String? {
        let lowercased = name.lowercased()
        for (key, value) in headers {
            if key.lowercased() == lowercased {
                return value
            }
        }
        return nil
    }
}

/// Injectable HTTP transport protocol used by `DataForStartupsClient`.
public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

/// Default `HTTPTransport` backed by `URLSession` (macOS, iOS, tvOS, watchOS, and Linux).
public final class URLSessionHTTPTransport: HTTPTransport, @unchecked Sendable {
    private let session: URLSession
    private let timeoutInterval: TimeInterval

    public init(
        session: URLSession = .shared,
        timeoutInterval: TimeInterval = 30
    ) {
        self.session = session
        self.timeoutInterval = timeoutInterval
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url, timeoutInterval: timeoutInterval)
        urlRequest.httpMethod = request.method
        urlRequest.httpBody = request.body
        for (key, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }

        let (data, response): (Data, URLResponse)
        #if canImport(FoundationNetworking)
        (data, response) = try await performDataTask(urlRequest)
        #else
        (data, response) = try await session.data(for: urlRequest)
        #endif

        guard let httpResponse = response as? HTTPURLResponse else {
            throw DataForStartupsError.transportError(message: "Received non-HTTP response.")
        }

        var normalizedHeaders: [String: String] = [:]
        for (key, value) in httpResponse.allHeaderFields {
            normalizedHeaders[String(describing: key)] = String(describing: value)
        }

        return HTTPResponse(
            statusCode: httpResponse.statusCode,
            headers: normalizedHeaders,
            body: data
        )
    }

    #if canImport(FoundationNetworking)
    private func performDataTask(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            let task = session.dataTask(with: request) { data, response, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let response = response else {
                    continuation.resume(
                        throwing: DataForStartupsError.transportError(message: "Missing HTTP response.")
                    )
                    return
                }
                continuation.resume(returning: (data ?? Data(), response))
            }
            task.resume()
        }
    }
    #endif
}
