# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-31

Follows version 1.1.0 of the REST API.

### Added
- `Datasets` with constants for all 11 datasets.
- `access` on `DatasetSummary` and `DatasetDescription`, and `previewLimited` on query responses.
- `code` and `resetsAt` on `.paymentRequired`, which tell `row_limit_reached` from `payment_required`.
- `code` on `.rateLimited` and `.notFound`.
- The newer fields of `DirectoryRow`: category, cost text and traffic.
- `scripts/check-contract.sh` and a daily workflow that compare the pinned contract with the live API.

### Changed
- `queryAll` throws `QueryAllError` when a page fails. It holds the rows of the pages before, because those count against the month.
- `SchemaFamily` is an open value instead of a fixed enum, and `schemaFamily` has that type. A family the SDK does not know keeps its name.
- Export links work for 15 minutes and 3 downloads.
- The README installs from GitHub.

## [0.1.0] - 2026-12-23

### Added
- Initial release of the official Swift SDK for the DataForStartups REST API (`https://api.dataforstartups.io`).
- Async/await `DataForStartupsClient` (`Sendable`) with injectable `HTTPTransport` defaulting to `URLSession`.
- Support for all 7 datasets across the `directory`, `x_launch`, and `perk` schema families.
- Methods: `listDatasets()`, `describeDataset(_:)`, `queryDataset(_:request:)`, `queryDirectories(_:request:)`, `queryAll(_:request:)`, `exportDataset(_:request:)`, `downloadExport(_:)`, and `getAuthProviders()`.
- Typed `DataForStartupsError` enum conforming to `LocalizedError` with token and `Authorization` header redaction.
- Automatic retries with `Retry-After` (delta-seconds and HTTP-date) and fail-fast protection on safe reads, with no automatic retries on `exportDataset`.
- Pinned OpenAPI 3.1 contract (`openapi/openapi.json`) and SHA-256 digest verification (`openapi/contract.sha256`).
