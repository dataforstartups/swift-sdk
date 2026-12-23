# DataForStartups Swift SDK

Official Swift SDK for the [DataForStartups](https://dataforstartups.io) REST API (`https://api.dataforstartups.io`).

Supports Swift 5.9+ on macOS, iOS, tvOS, watchOS, and Linux (`Foundation` / `FoundationNetworking`).

## Installation

Add `DataForStartups` to your `Package.swift` dependencies:

```swift
dependencies: [
    .package(url: "https://github.com/dataforstartups/swift-sdk.git", from: "0.1.0"),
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
let allRows = try await client.queryAll("startup-directories", request: QueryRequest(limit: 100))
print("Total rows: \(allRows.count)")
```

### Export and download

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

All API failures throw `DataForStartupsError`:

- `.authentication(message:code:)` — HTTP `401` / `403`
- `.paymentRequired(message:checkoutURL:)` — HTTP `402` (includes `checkoutURL`)
- `.rateLimited(message:retryAfterSeconds:)` — HTTP `429` (includes parsed `Retry-After`)
- `.notFound(message:)` — HTTP `404`
- `.invalidRequest(message:code:)` — HTTP `400`
- `.apiError(statusCode:code:message:)` — other non-2xx responses
- `.transportError(message:)` / `.decodingError(message:)` — network or JSON errors

Tokens and `Authorization` headers are never included in error messages or descriptions.

## Retries

- Safe read endpoints (`GET` and `POST /v1/datasets/{dataset}/query`) automatically retry up to `maxRetries` (default `2`) on `429`, `502`, `503`, and `504`, honoring `Retry-After` (delta-seconds and HTTP-date).
- If `Retry-After` exceeds `maxRetryDelay` (default `10` seconds), the client fails fast instead of sleeping for a shorter capped duration.
- `exportDataset` (`POST /v1/datasets/{dataset}/export`) is never retried automatically.

## Testing

```bash
swift test
```

## License

MIT — see [LICENSE](LICENSE).
