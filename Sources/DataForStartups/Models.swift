import Foundation

/// Dataset schema family returned by the DataForStartups API.
public enum SchemaFamily: String, Codable, Sendable, Equatable, Hashable {
    case directory
    case xLaunch = "x_launch"
    case perk
}

/// Summary metadata for a dataset returned by `GET /v1/datasets`.
public struct DatasetSummary: Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let description: String
    public let schemaFamily: String
    public let fields: [String]
    public let updatedAt: String

    public init(
        id: String,
        title: String,
        description: String,
        schemaFamily: String,
        fields: [String],
        updatedAt: String
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.schemaFamily = schemaFamily
        self.fields = fields
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case schemaFamily = "schema_family"
        case fields
        case updatedAt = "updated_at"
    }
}

struct DatasetListResponse: Codable, Sendable {
    let datasets: [DatasetSummary]
}

/// Schema description for an individual dataset field.
public struct FieldDescriptor: Codable, Sendable, Equatable {
    public let name: String
    public let type: String
    public let values: [String]?
    public let description: String

    public init(
        name: String,
        type: String,
        values: [String]? = nil,
        description: String
    ) {
        self.name = name
        self.type = type
        self.values = values
        self.description = description
    }
}

/// Full schema description for a dataset returned by `GET /v1/datasets/{dataset}`.
public struct DatasetDescription: Codable, Sendable, Equatable {
    public let dataset: String
    public let title: String
    public let description: String
    public let schemaFamily: String
    public let updatedAt: String
    public let fields: [FieldDescriptor]

    public init(
        dataset: String,
        title: String,
        description: String,
        schemaFamily: String,
        updatedAt: String,
        fields: [FieldDescriptor]
    ) {
        self.dataset = dataset
        self.title = title
        self.description = description
        self.schemaFamily = schemaFamily
        self.updatedAt = updatedAt
        self.fields = fields
    }

    enum CodingKeys: String, CodingKey {
        case dataset
        case title
        case description
        case schemaFamily = "schema_family"
        case updatedAt = "updated_at"
        case fields
    }
}

/// Strongly-typed row model for `directory` schema family datasets
/// (`startup-directories`, `mcp-directories`, `design-directories`, `mac-app-directories`).
public struct DirectoryRow: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let url: String
    public let submitURL: String?
    public let dataset: String?
    public let kind: String?
    public let submitVia: String?
    public let cost: String?
    public let priceUSD: Double?
    public let linkRel: String?
    public let requiresAccount: Bool?
    public let requiresBacklink: Bool?
    public let requirements: String?
    public let status: String?
    public let lastVerified: String?
    public let notes: String?
    public let domainRating: Int?
    public let monthlyVisits: Int?

    public init(
        id: String,
        name: String,
        url: String,
        submitURL: String? = nil,
        dataset: String? = nil,
        kind: String? = nil,
        submitVia: String? = nil,
        cost: String? = nil,
        priceUSD: Double? = nil,
        linkRel: String? = nil,
        requiresAccount: Bool? = nil,
        requiresBacklink: Bool? = nil,
        requirements: String? = nil,
        status: String? = nil,
        lastVerified: String? = nil,
        notes: String? = nil,
        domainRating: Int? = nil,
        monthlyVisits: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.submitURL = submitURL
        self.dataset = dataset
        self.kind = kind
        self.submitVia = submitVia
        self.cost = cost
        self.priceUSD = priceUSD
        self.linkRel = linkRel
        self.requiresAccount = requiresAccount
        self.requiresBacklink = requiresBacklink
        self.requirements = requirements
        self.status = status
        self.lastVerified = lastVerified
        self.notes = notes
        self.domainRating = domainRating
        self.monthlyVisits = monthlyVisits
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case url
        case submitURL = "submit_url"
        case dataset
        case kind
        case submitVia = "submit_via"
        case cost
        case priceUSD = "price_usd"
        case linkRel = "link_rel"
        case requiresAccount = "requires_account"
        case requiresBacklink = "requires_backlink"
        case requirements
        case status
        case lastVerified = "last_verified"
        case notes
        case domainRating = "domain_rating"
        case monthlyVisits = "monthly_visits"
    }
}

/// Request payload for `POST /v1/datasets/{dataset}/query`.
public struct QueryRequest: Codable, Sendable, Equatable {
    public var filters: [String: JSONValue]?
    public var sort: String?
    public var limit: Int?
    public var cursor: String?

    public init(
        filters: [String: JSONValue]? = nil,
        sort: String? = nil,
        limit: Int? = nil,
        cursor: String? = nil
    ) {
        self.filters = filters
        self.sort = sort
        self.limit = limit
        self.cursor = cursor
    }
}

/// Generic paginated response for `POST /v1/datasets/{dataset}/query`.
public struct TypedQueryResponse<Row: Decodable & Sendable>: Decodable, Sendable {
    public let rows: [Row]
    public let nextCursor: String?

    public init(rows: [Row], nextCursor: String?) {
        self.rows = rows
        self.nextCursor = nextCursor
    }

    enum CodingKeys: String, CodingKey {
        case rows
        case nextCursor = "next_cursor"
    }
}

extension TypedQueryResponse: Equatable where Row: Equatable {}

/// Untyped query response containing dictionary rows (`[String: JSONValue]`).
public typealias QueryResponse = TypedQueryResponse<[String: JSONValue]>

/// Output file format for `POST /v1/datasets/{dataset}/export`.
public enum ExportFormat: String, Codable, Sendable, Equatable {
    case csv
    case json
}

/// Request payload for `POST /v1/datasets/{dataset}/export`.
public struct ExportRequest: Codable, Sendable, Equatable {
    public var format: ExportFormat
    public var filters: [String: JSONValue]?

    public init(format: ExportFormat, filters: [String: JSONValue]? = nil) {
        self.format = format
        self.filters = filters
    }
}

/// Response payload for `POST /v1/datasets/{dataset}/export`.
public struct ExportResponse: Codable, Sendable, Equatable {
    public let url: String
    public let expiresAt: String

    public init(url: String, expiresAt: String) {
        self.url = url
        self.expiresAt = expiresAt
    }

    enum CodingKeys: String, CodingKey {
        case url
        case expiresAt = "expires_at"
    }
}

/// Response payload for `GET /v1/auth/providers`.
public struct AuthProvidersResponse: Codable, Sendable, Equatable {
    public let emailOTP: Bool
    public let google: Bool
    public let github: Bool

    public init(emailOTP: Bool, google: Bool, github: Bool) {
        self.emailOTP = emailOTP
        self.google = google
        self.github = github
    }

    enum CodingKeys: String, CodingKey {
        case emailOTP = "email_otp"
        case google
        case github
    }
}

struct APIErrorBody: Decodable, Sendable {
    let error: String?
    let message: String?
    let checkoutURL: String?

    enum CodingKeys: String, CodingKey {
        case error
        case message
        case checkoutURL = "checkout_url"
    }
}
