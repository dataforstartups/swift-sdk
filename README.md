# DataForStartups Swift SDK

Official Swift SDK for the [DataForStartups](https://dataforstartups.io) REST API (`https://api.dataforstartups.io`).

Supports Swift 5.9+ on macOS, iOS, tvOS, watchOS, and Linux (`Foundation` / `FoundationNetworking`).

## Installation

Add the GitHub repo to your `Package.swift` dependencies:

```swift
dependencies: [
    .package(url: "https://github.com/dataforstartups/swift-sdk.git", branch: "main"),
]
```

Then add `"DataForStartups"` to your target's dependencies:

```swift
targets: [
    .target(
        name: "MyApp",
        dependencies: [
            .product(name: "DataForStartups", package: "swift-sdk"),
        ]
    ),
]
```

## Datasets

| Dataset | Schema family |
| --- | --- |
| `startup-directories`, `mcp-directories`, `design-directories`, `mac-app-directories` | `directory` |
| `x-launches` | `x_launch` |
| `startup-credits`, `oss-perks` | `perk` |
| `ambassador-programs` | `ambassador` |
| `founder-posts` | `post` |
| `ugc-posts` | `ugc` |
| `angel-investors` | `angel` |

The API can add more. A dataset, schema family, access value or error code that this SDK does not know arrives as its plain value (`schemaFamily.rawValue`, `access.rawValue`).

## Rows a Month

| Plan | Rows a month |
| --- | --- |
| Free | 300 |
| Founder, Lifetime | 3,000 |
| Team | 10,000 |

- Every row you get counts, also one you got before. Filter first and set a limit.
- The Free plan gets 25 rows each of `founder-posts` and `ugc-posts` (`access` is `paid`). All other datasets are free within the 300 rows.
- Exports need a paid plan, and every row in the file counts. A link works for 15 minutes and 3 downloads.
- When the rows run out in the middle of a query, you get the ones that are left and a next cursor. The next call fails with `row_limit_reached`.

`Datasets`, `SchemaFamily` and `Access` have constants for these.

## Authentication

Pass a Bearer token directly or set one of the supported environment variables (checked in order):

1. `DATAFORSTARTUPS_API_KEY`
2. `DFS_TOKEN`
3. `DATAFORSTARTUPS_TOKEN`

```swift
import DataForStartups

// Reads token from DATAFORSTARTUPS_API_KEY / DFS_TOKEN / DATAFORSTARTUPS_TOKEN
let client = DataForStartupsClient()

// Or provide a token explicitly
let clientWithToken = DataForStartupsClient(token: "dfs_your_token_here")
```

## Usage

### List and describe datasets

```swift
let datasets = try await client.listDatasets()
for dataset in datasets {
    print("\(dataset.id) (\(dataset.schemaFamily)): \(dataset.title)")
}

let schema = try await client.describeDataset("startup-directories")
for field in schema.fields {
    print("\(field.name): \(field.type)")
}
```

### Query a dataset

```swift
let request = QueryRequest(
    filters: [
        "cost": .string("free"),
        "status": .string("live"),
        "requires_backlink": .bool(false),
    ],
    sort: "last_verified",
    limit: 25
)

// Generic rows ([String: JSONValue])
let page = try await client.queryDataset("startup-directories", request: request)
print("Fetched \(page.rows.count) rows, nextCursor: \(page.nextCursor ?? "none")")

// Strongly-typed directory rows
let directories = try await client.queryDirectories("mac-app-directories", request: request)
for dir in directories.rows {
    print("\(dir.name) — \(dir.url)")
}
```

### Auto-paginate all pages

```swift
var rows: [[String: JSONValue]] = []
do {
    rows = try await client.queryAll("startup-credits", request: QueryRequest(filters: ["category": "cloud"]))
} catch let error as QueryAllError<[String: JSONValue]> {
    rows = error.rows // from the pages before the one that failed
    print(error.underlyingError)
}
print("Rows: \(rows.count)")
```

Rows count against your month, so `queryAll` never throws away the ones it has. With `queryAll(_:request:as:)` the error is `QueryAllError<Row>` of your own row type.

### Export and download

Exports need a paid plan. The link works for 15 minutes and 3 downloads.

```swift
let export = try await client.exportDataset(
    "startup-directories",
    request: ExportRequest(format: .csv, filters: ["status": .string("live")])
)
let csv = try await client.downloadExport(export.url)
```

### Check enabled auth providers

```swift
let providers = try await client.getAuthProviders()
print("Email OTP: \(providers.emailOTP), Google: \(providers.google), GitHub: \(providers.github)")
```

## Error Handling

All API failures throw `DataForStartupsError`. `queryAll` wraps it in a `QueryAllError`, together with the rows it already has.

- `.authentication(message:code:)` — HTTP `401` / `403`
- `.paymentRequired(message:code:checkoutURL:resetsAt:)` — HTTP `402`
- `.rateLimited(message:retryAfterSeconds:code:)` — HTTP `429` (includes parsed `Retry-After`)
- `.notFound(message:code:)` — HTTP `404`
- `.invalidRequest(message:code:)` — HTTP `400`
- `.apiError(statusCode:message:code:)` — other non-2xx responses
- `.transportError(message:)` / `.decodingError(message:)` — network or JSON errors

HTTP 402 has two codes:

- `payment_required`: the Free plan does not include this. The checkout URL is where to upgrade.
- `row_limit_reached`: the rows of this month are used up, or an export has more rows than you have left. The reset time says when you get new ones. There is a checkout URL only if a bigger plan helps.

```swift
do {
    _ = try await client.queryDataset("angel-investors")
} catch DataForStartupsError.paymentRequired(let message, let code, _, let resetsAt) {
    print(message)
    if code == "row_limit_reached" {
        print("New rows on \(resetsAt ?? "the first of the month")")
    }
}
```

Tokens and `Authorization` headers are never included in error messages or descriptions.

## Retries

The API allows 60 calls a minute. After that it answers `429` with `Retry-After: 60`.

- Safe read endpoints (`GET` and `POST /v1/datasets/{dataset}/query`) automatically retry up to `maxRetries` (default `2`) on `429`, `502`, `503`, and `504`, honoring `Retry-After` (delta-seconds and HTTP-date).
- If `Retry-After` exceeds `maxRetryDelay` (default `10` seconds), the client fails fast instead of sleeping for a shorter capped duration.
- `exportDataset` (`POST /v1/datasets/{dataset}/export`) is never retried automatically.

## Testing

```bash
swift test
bash scripts/check-contract.sh # compares openapi/openapi.json with the live API
```

## License

MIT — see [LICENSE](LICENSE).
