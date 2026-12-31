import Foundation
import XCTest
@testable import DataForStartups

private final class MockHTTPTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [Result<HTTPResponse, Error>]
    private(set) var requests: [HTTPRequest] = []

    init(results: [Result<HTTPResponse, Error>]) {
        self.responses = results
    }

    convenience init(responses: [HTTPResponse]) {
        self.init(results: responses.map { .success($0) })
    }

    private func nextResponse(for request: HTTPRequest) -> Result<HTTPResponse, Error> {
        lock.lock()
        defer { lock.unlock() }
        requests.append(request)
        guard !responses.isEmpty else {
            fatalError("MockHTTPTransport ran out of stubbed responses for \(request.method) \(request.url)")
        }
        return responses.removeFirst()
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        switch nextResponse(for: request) {
        case .success(let response):
            return response
        case .failure(let error):
            throw error
        }
    }
}

private final class SleepRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var delays: [TimeInterval] = []

    func record(_ delay: TimeInterval) {
        lock.lock()
        delays.append(delay)
        lock.unlock()
    }
}

final class DataForStartupsClientTests: XCTestCase {
    private func jsonResponse(
        statusCode: Int = 200,
        headers: [String: String] = [:],
        json: String
    ) -> HTTPResponse {
        HTTPResponse(
            statusCode: statusCode,
            headers: headers,
            body: Data(json.utf8)
        )
    }

    // MARK: - Auth & Configuration

    func testAuthorizationHeaderSentFromTokenAndEnvVars() async throws {
        let secret = "dfs_secret_token_12345"
        let transport = MockHTTPTransport(responses: [
            jsonResponse(json: #"{"datasets":[]}"#),
        ])

        let client = DataForStartupsClient(token: secret, transport: transport)
        let datasets = try await client.listDatasets()
        XCTAssertTrue(datasets.isEmpty)
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(transport.requests[0].headers["Authorization"], "Bearer \(secret)")
        XCTAssertEqual(transport.requests[0].url.absoluteString, "https://api.dataforstartups.io/v1/datasets")
    }

    func testEnvironmentVariablePrecedence() async throws {
        let cases: [([String: String], String)] = [
            (
                [
                    "DATAFORSTARTUPS_API_KEY": "from_api_key",
                    "DFS_TOKEN": "from_dfs_token",
                    "DATAFORSTARTUPS_TOKEN": "from_token",
                ],
                "Bearer from_api_key"
            ),
            (
                [
                    "DFS_TOKEN": "from_dfs_token",
                    "DATAFORSTARTUPS_TOKEN": "from_token",
                ],
                "Bearer from_dfs_token"
            ),
            (
                [
                    "DATAFORSTARTUPS_TOKEN": "from_token",
                ],
                "Bearer from_token"
            ),
        ]

        for (env, expectedHeader) in cases {
            let transport = MockHTTPTransport(responses: [
                jsonResponse(json: #"{"datasets":[]}"#),
            ])
            let client = DataForStartupsClient(environment: env, transport: transport)
            _ = try await client.listDatasets()
            XCTAssertEqual(transport.requests.first?.headers["Authorization"], expectedHeader)
        }
    }

    func testMissingTokenThrowsAuthenticationError() async {
        let transport = MockHTTPTransport(responses: [])
        let client = DataForStartupsClient(environment: [:], transport: transport)

        do {
            _ = try await client.listDatasets()
            XCTFail("Expected authentication error")
        } catch let error as DataForStartupsError {
            guard case .authentication(_, let code) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(code, "unauthorized")
            XCTAssertTrue(transport.requests.isEmpty)
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    // MARK: - Endpoints

    func testListAndDescribeDatasets() async throws {
        let listJSON = """
        {
          "datasets": [
            {
              "id": "startup-directories",
              "title": "Startup Directories",
              "description": "Verified startup launch directories",
              "schema_family": "directory",
              "access": "free",
              "fields": ["id", "name", "url"],
              "updated_at": "2026-12-22"
            },
            {
              "id": "x-launches",
              "title": "X Launches",
              "description": "Startup launches on X",
              "schema_family": "x_launch",
              "access": "free",
              "fields": ["id", "likes", "views"],
              "updated_at": "2026-12-22"
            },
            {
              "id": "oss-perks",
              "title": "OSS Perks",
              "description": "Open source perks",
              "schema_family": "perk",
              "access": "free",
              "fields": ["id", "provider", "value_usd"],
              "updated_at": "2026-12-22"
            }
          ]
        }
        """

        let describeJSON = """
        {
          "dataset": "startup-directories",
          "title": "Startup Directories",
          "description": "Verified startup launch directories",
          "schema_family": "directory",
          "access": "free",
          "updated_at": "2026-12-22",
          "fields": [
            {
              "name": "cost",
              "type": "enum",
              "values": ["free", "paid", "freemium"],
              "description": "Submission cost model"
            }
          ]
        }
        """

        let transport = MockHTTPTransport(responses: [
            jsonResponse(json: listJSON),
            jsonResponse(json: describeJSON),
        ])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        let datasets = try await client.listDatasets()
        XCTAssertEqual(datasets.count, 3)
        XCTAssertEqual(datasets[0].id, "startup-directories")
        XCTAssertEqual(datasets[0].schemaFamily, "directory")
        XCTAssertEqual(datasets[1].schemaFamily, "x_launch")
        XCTAssertEqual(datasets[2].schemaFamily, "perk")

        let description = try await client.describeDataset("startup-directories")
        XCTAssertEqual(description.dataset, "startup-directories")
        XCTAssertEqual(description.fields.count, 1)
        XCTAssertEqual(description.fields[0].values, ["free", "paid", "freemium"])
        XCTAssertEqual(
            transport.requests[1].url.absoluteString,
            "https://api.dataforstartups.io/v1/datasets/startup-directories"
        )
    }

    func testUnknownDatasetFamilyAndAccessAreKept() async throws {
        let transport = MockHTTPTransport(responses: [
            jsonResponse(json: """
            {"datasets":[{"id":"moon-bases","title":"Moon bases","description":"","schema_family":"moon_base",\
            "access":"invite_only","fields":["id"],"updated_at":"2026-12-31"}]}
            """),
            jsonResponse(json: """
            {"dataset":"moon-bases","title":"Moon bases","description":"","schema_family":"ugc",\
            "access":"paid","updated_at":"2026-12-31","fields":[]}
            """),
            jsonResponse(json: #"{"rows":[{"id":"base-1","crew":4}],"next_cursor":null,"preview_limited":true}"#),
        ])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        let list = try await client.listDatasets()
        XCTAssertEqual(list[0].id, "moon-bases")
        XCTAssertEqual(list[0].schemaFamily.rawValue, "moon_base")
        XCTAssertEqual(list[0].access.rawValue, "invite_only")

        let encoded = try JSONEncoder().encode(list[0])
        XCTAssertEqual(try JSONDecoder().decode(DatasetSummary.self, from: encoded), list[0])
        let raw = try JSONDecoder().decode([String: JSONValue].self, from: encoded)
        XCTAssertEqual(raw["schema_family"], "moon_base")

        let description = try await client.describeDataset("moon-bases")
        XCTAssertEqual(description.schemaFamily, .ugc)
        XCTAssertEqual(description.access, .paid)

        let page = try await client.queryDataset("moon-bases")
        XCTAssertEqual(page.rows[0]["crew"], 4)
        XCTAssertTrue(page.previewLimited)
    }

    func testQueryDirectoriesDecodesTypedRows() async throws {
        let responseJSON = """
        {
          "rows": [
            {
              "id": "awesome-mac",
              "name": "awesome-mac",
              "url": "https://github.com/jaywcjlove/awesome-mac",
              "submit_url": "https://github.com/jaywcjlove/awesome-mac/pulls",
              "dataset": "mac-app-directories",
              "kind": "github_list",
              "submit_via": "pull_request",
              "cost": "free",
              "price_usd": null,
              "link_rel": "unknown",
              "requires_account": true,
              "requires_backlink": false,
              "requirements": "Mac apps only",
              "status": "live",
              "last_verified": "2026-12-21",
              "notes": null,
              "domain_rating": 96,
              "monthly_visits": null
            }
          ],
          "next_cursor": null
        }
        """

        let transport = MockHTTPTransport(responses: [jsonResponse(json: responseJSON)])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        let req = QueryRequest(
            filters: ["cost": .string("free"), "requires_backlink": .bool(false)],
            sort: "last_verified",
            limit: 10
        )
        let result = try await client.queryDirectories("mac-app-directories", request: req)

        XCTAssertEqual(result.rows.count, 1)
        XCTAssertNil(result.nextCursor)
        let row = result.rows[0]
        XCTAssertEqual(row.id, "awesome-mac")
        XCTAssertEqual(row.domainRating, 96)
        XCTAssertEqual(row.requiresAccount, true)
        XCTAssertEqual(row.requiresBacklink, false)
        XCTAssertNil(row.priceUSD)
    }

    func testExportAndDownloadExportAndAuthProviders() async throws {
        let exportJSON = """
        {
          "url": "https://api.dataforstartups.io/v1/exports/9e5f1a20-7c4d-4c8b-9f12-1a2b3c4d5e6f",
          "expires_at": "2026-12-23T02:00:00.000Z"
        }
        """
        let csvBody = "id,name\n1,Product Hunt\n"
        let providersJSON = """
        {
          "email_otp": true,
          "google": true,
          "github": false
        }
        """

        let transport = MockHTTPTransport(responses: [
            jsonResponse(json: exportJSON),
            HTTPResponse(statusCode: 200, body: Data(csvBody.utf8)),
            HTTPResponse(statusCode: 200, body: Data(csvBody.utf8)),
            jsonResponse(json: providersJSON),
        ])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        let export = try await client.exportDataset(
            "startup-directories",
            request: ExportRequest(format: .csv, filters: ["status": .string("live")])
        )
        XCTAssertEqual(
            export.url,
            "https://api.dataforstartups.io/v1/exports/9e5f1a20-7c4d-4c8b-9f12-1a2b3c4d5e6f"
        )
        XCTAssertEqual(export.expiresAt, "2026-12-23T02:00:00.000Z")

        let downloadedByURL = try await client.downloadExport(export.url)
        XCTAssertEqual(downloadedByURL, csvBody)
        XCTAssertEqual(transport.requests[1].url.absoluteString, export.url)

        let downloadedByID = try await client.downloadExport("9e5f1a20-7c4d-4c8b-9f12-1a2b3c4d5e6f")
        XCTAssertEqual(downloadedByID, csvBody)
        XCTAssertEqual(transport.requests[2].url.absoluteString, export.url)

        let providers = try await client.getAuthProviders()
        XCTAssertEqual(providers, AuthProvidersResponse(emailOTP: true, google: true, github: false))
    }

    // MARK: - Pagination

    func testQueryAllHandlesEmptySinglePage() async throws {
        let transport = MockHTTPTransport(responses: [
            jsonResponse(json: #"{"rows":[],"next_cursor":null}"#),
        ])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        let rows = try await client.queryAll("startup-directories")
        XCTAssertTrue(rows.isEmpty)
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testQueryAllContinuesAcrossEmptyIntermediatePageWithNextCursor() async throws {
        let transport = MockHTTPTransport(responses: [
            jsonResponse(json: #"{"rows":[{"id":"row-1"}],"next_cursor":"cursor-1"}"#),
            jsonResponse(json: #"{"rows":[],"next_cursor":"cursor-2"}"#),
            jsonResponse(json: #"{"rows":[{"id":"row-2"},{"id":"row-3"}],"next_cursor":null}"#),
        ])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        let rows = try await client.queryAll("startup-directories", request: QueryRequest(limit: 2))
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows.compactMap { $0["id"]?.stringValue }, ["row-1", "row-2", "row-3"])
        XCTAssertEqual(transport.requests.count, 3)

        let secondBody = try JSONDecoder().decode(QueryRequest.self, from: try XCTUnwrap(transport.requests[1].body))
        XCTAssertEqual(secondBody.cursor, "cursor-1")

        let thirdBody = try JSONDecoder().decode(QueryRequest.self, from: try XCTUnwrap(transport.requests[2].body))
        XCTAssertEqual(thirdBody.cursor, "cursor-2")
    }

    func testQueryAllStopsIfCursorDoesNotAdvance() async throws {
        let transport = MockHTTPTransport(responses: [
            jsonResponse(json: #"{"rows":[{"id":"row-1"}],"next_cursor":"stuck"}"#),
            jsonResponse(json: #"{"rows":[{"id":"row-2"}],"next_cursor":"stuck"}"#),
        ])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        let rows = try await client.queryAll("startup-directories")
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(transport.requests.count, 2)
    }

    func testQueryAllKeepsRowsWhenTheMonthRunsOut() async throws {
        let firstPage = #"{"rows":[{"id":"row-1"},{"id":"row-2"}],"next_cursor":"cursor-2"}"#
        for (code, checkout) in [("row_limit_reached", nil), ("seat_limit_reached", "https://app.example/upgrade")] {
            var body: [String: JSONValue] = [
                "error": .string(code),
                "message": "You used the 300 rows of this month.",
                "resets_at": "2027-01-01T00:00:00.000Z",
            ]
            body["checkout_url"] = checkout.map { .string($0) }
            let transport = MockHTTPTransport(responses: [
                jsonResponse(json: firstPage),
                HTTPResponse(statusCode: 402, body: try JSONEncoder().encode(body)),
            ])
            let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

            do {
                _ = try await client.queryAll(Datasets.angelInvestors)
                XCTFail("Expected QueryAllError")
            } catch let error as QueryAllError<[String: JSONValue]> {
                XCTAssertEqual(error.rows.compactMap { $0["id"]?.stringValue }, ["row-1", "row-2"])
                XCTAssertEqual(
                    error.underlyingError as? DataForStartupsError,
                    .paymentRequired(
                        message: "You used the 300 rows of this month.",
                        code: code,
                        checkoutURL: checkout,
                        resetsAt: "2027-01-01T00:00:00.000Z"
                    )
                )
            }
        }
    }

    // MARK: - Error Mapping & Token Non-Leakage

    func test401And403NeverLeakTokenOrAuthorizationHeader() async {
        let secret = "dfs_super_secret_token_987654321"
        let echoedBody = """
        {
          "error": "unauthorized",
          "message": "Rejected Authorization: Bearer \(secret) for token \(secret)"
        }
        """
        let forbiddenBody = """
        {
          "error": "insufficient_scope",
          "message": "Token \(secret) lacks datasets:export with Authorization: Bearer \(secret)"
        }
        """

        let transport = MockHTTPTransport(responses: [
            jsonResponse(statusCode: 401, json: echoedBody),
            jsonResponse(statusCode: 403, json: forbiddenBody),
        ])
        let client = DataForStartupsClient(token: secret, transport: transport)

        for action in [
            { () async throws -> Void in _ = try await client.listDatasets() },
            { () async throws -> Void in
                _ = try await client.exportDataset("startup-directories", request: ExportRequest(format: .csv))
            },
        ] {
            do {
                try await action()
                XCTFail("Expected authentication error")
            } catch let error as DataForStartupsError {
                guard case .authentication(let message, _) = error else {
                    return XCTFail("Expected .authentication, got \(error)")
                }
                let representations = [
                    message,
                    error.localizedDescription,
                    error.description,
                    error.debugDescription,
                    String(describing: error),
                    String(reflecting: error),
                ]
                for rep in representations {
                    XCTAssertFalse(rep.contains(secret), "Error leaked secret token: \(rep)")
                    XCTAssertFalse(
                        rep.lowercased().contains("authorization:"),
                        "Error leaked Authorization header: \(rep)"
                    )
                }
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func test402PaymentRequiredIncludesCheckoutURL() async {
        let checkout = "https://checkout.dodopayments.com/session/abc123"
        let transport = MockHTTPTransport(responses: [
            jsonResponse(
                statusCode: 402,
                json: #"{"error":"payment_required","message":"Free plan limit reached","checkout_url":"\#(checkout)"}"#
            ),
        ])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        do {
            _ = try await client.queryDataset("startup-directories")
            XCTFail("Expected paymentRequired error")
        } catch let error as DataForStartupsError {
            guard case .paymentRequired(let message, let code, let checkoutURL, let resetsAt) = error else {
                return XCTFail("Expected .paymentRequired, got \(error)")
            }
            XCTAssertEqual(message, "Free plan limit reached")
            XCTAssertEqual(checkoutURL, checkout)
            XCTAssertEqual(code, "payment_required")
            XCTAssertNil(resetsAt)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test400And404Errors() async {
        let transport = MockHTTPTransport(responses: [
            jsonResponse(
                statusCode: 400,
                json: #"{"error":"invalid_filter","message":"Unknown filter field foo"}"#
            ),
            jsonResponse(
                statusCode: 404,
                json: #"{"error":"not_found","message":"Dataset does not exist"}"#
            ),
        ])
        let client = DataForStartupsClient(token: "dfs_tok", transport: transport)

        do {
            _ = try await client.queryDataset("startup-directories")
            XCTFail("Expected invalidRequest")
        } catch let error as DataForStartupsError {
            XCTAssertEqual(error, .invalidRequest(message: "Unknown filter field foo", code: "invalid_filter"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            _ = try await client.describeDataset("unknown-dataset")
            XCTFail("Expected notFound")
        } catch let error as DataForStartupsError {
            XCTAssertEqual(error, .notFound(message: "Dataset does not exist", code: "not_found"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Retries & Retry-After

    func testSafeReadRetriesOn429HonoringRetryAfterDeltaSeconds() async throws {
        let sleepRecorder = SleepRecorder()
        let transport = MockHTTPTransport(responses: [
            jsonResponse(
                statusCode: 429,
                headers: ["Retry-After": "2"],
                json: #"{"error":"rate_limited","message":"Too many requests"}"#
            ),
            jsonResponse(statusCode: 200, json: #"{"datasets":[]}"#),
        ])
        let client = DataForStartupsClient(
            token: "dfs_tok",
            maxRetries: 2,
            maxRetryDelay: 10,
            transport: transport,
            sleep: { sleepRecorder.record($0) }
        )

        let datasets = try await client.listDatasets()
        XCTAssertTrue(datasets.isEmpty)
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertEqual(sleepRecorder.delays, [2.0])
    }

    func testSafeReadRetriesOn429HonoringRetryAfterHTTPDate() async throws {
        let sleepRecorder = SleepRecorder()
        let fixedNow = Date(timeIntervalSince1970: 1_766_476_800) // Tue, 23 Dec 2025 08:00:00 GMT
        let transport = MockHTTPTransport(responses: [
            jsonResponse(
                statusCode: 429,
                headers: ["retry-after": "Tue, 23 Dec 2025 08:00:04 GMT"],
                json: #"{"error":"rate_limited","message":"Slow down"}"#
            ),
            jsonResponse(statusCode: 200, json: #"{"rows":[],"next_cursor":null}"#),
        ])
        let client = DataForStartupsClient(
            token: "dfs_tok",
            maxRetries: 2,
            maxRetryDelay: 10,
            transport: transport,
            sleep: { sleepRecorder.record($0) },
            now: { fixedNow }
        )

        let page = try await client.queryDataset("startup-directories")
        XCTAssertTrue(page.rows.isEmpty)
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertEqual(sleepRecorder.delays.count, 1)
        XCTAssertEqual(sleepRecorder.delays[0], 4.0, accuracy: 0.001)
    }

    func testSafeReadRetriesOn503UpToMaxRetries() async throws {
        let sleepRecorder = SleepRecorder()
        let transport = MockHTTPTransport(responses: [
            jsonResponse(statusCode: 502, json: #"{"error":"bad_gateway","message":"Upstream error"}"#),
            jsonResponse(statusCode: 503, json: #"{"error":"unavailable","message":"Unavailable"}"#),
            jsonResponse(statusCode: 200, json: #"{"datasets":[]}"#),
        ])
        let client = DataForStartupsClient(
            token: "dfs_tok",
            maxRetries: 2,
            maxRetryDelay: 10,
            baseRetryDelay: 0.5,
            transport: transport,
            sleep: { sleepRecorder.record($0) }
        )

        let datasets = try await client.listDatasets()
        XCTAssertTrue(datasets.isEmpty)
        XCTAssertEqual(transport.requests.count, 3)
        XCTAssertEqual(sleepRecorder.delays, [0.5, 1.0])
    }

    func testFailFastWhenRetryAfterExceedsMaxRetryDelay() async {
        let sleepRecorder = SleepRecorder()
        let transport = MockHTTPTransport(responses: [
            jsonResponse(
                statusCode: 429,
                headers: ["Retry-After": "30"],
                json: #"{"error":"rate_limited","message":"Rate limit exceeded"}"#
            ),
            jsonResponse(statusCode: 200, json: #"{"datasets":[]}"#),
        ])
        let client = DataForStartupsClient(
            token: "dfs_tok",
            maxRetries: 2,
            maxRetryDelay: 10,
            transport: transport,
            sleep: { sleepRecorder.record($0) }
        )

        do {
            _ = try await client.listDatasets()
            XCTFail("Expected fail-fast rateLimited error")
        } catch let error as DataForStartupsError {
            guard case .rateLimited(let message, let retryAfter, _) = error else {
                return XCTFail("Expected .rateLimited, got \(error)")
            }
            XCTAssertEqual(message, "Rate limit exceeded")
            XCTAssertEqual(retryAfter, 30.0)
            XCTAssertEqual(transport.requests.count, 1, "Must fail fast without retrying")
            XCTAssertTrue(sleepRecorder.delays.isEmpty, "Must not sleep when Retry-After exceeds maxRetryDelay")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testExportDatasetNeverRetriesOn429Or503() async {
        let sleepRecorder = SleepRecorder()
        let transport = MockHTTPTransport(responses: [
            jsonResponse(
                statusCode: 429,
                headers: ["Retry-After": "1"],
                json: #"{"error":"rate_limited","message":"Too many export requests"}"#
            ),
            jsonResponse(
                statusCode: 503,
                json: #"{"error":"unavailable","message":"Temporary outage"}"#
            ),
        ])
        let client = DataForStartupsClient(
            token: "dfs_tok",
            maxRetries: 3,
            maxRetryDelay: 10,
            transport: transport,
            sleep: { sleepRecorder.record($0) }
        )

        do {
            _ = try await client.exportDataset("startup-directories", request: ExportRequest(format: .csv))
            XCTFail("Expected rateLimited error")
        } catch let error as DataForStartupsError {
            guard case .rateLimited(_, let retryAfter, _) = error else {
                return XCTFail("Expected .rateLimited, got \(error)")
            }
            XCTAssertEqual(retryAfter, 1.0)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            _ = try await client.exportDataset("startup-directories", request: ExportRequest(format: .json))
            XCTFail("Expected apiError")
        } catch let error as DataForStartupsError {
            guard case .apiError(let statusCode, _, _) = error else {
                return XCTFail("Expected .apiError, got \(error)")
            }
            XCTAssertEqual(statusCode, 503)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertEqual(transport.requests.count, 2, "Each exportDataset call must execute exactly once without retries")
        XCTAssertTrue(sleepRecorder.delays.isEmpty, "exportDataset must never sleep/retry")
    }
}
