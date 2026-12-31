import Foundation

/// Datasets the API has today. Every method takes a plain string, so newer ones work too.
public enum Datasets {
    public static let startupDirectories = "startup-directories"
    public static let mcpDirectories = "mcp-directories"
    public static let designDirectories = "design-directories"
    public static let macAppDirectories = "mac-app-directories"
    public static let xLaunches = "x-launches"
    public static let startupCredits = "startup-credits"
    public static let ossPerks = "oss-perks"
    public static let ambassadorPrograms = "ambassador-programs"
    public static let founderPosts = "founder-posts"
    public static let ugcPosts = "ugc-posts"
    public static let angelInvestors = "angel-investors"
}

/// Schema family of a dataset. Datasets of one family have the same fields.
///
/// The API can add new ones, which arrive with their plain value in `rawValue`.
public struct SchemaFamily: RawRepresentable, Codable, Sendable, Hashable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    public var description: String { rawValue }

    public static let directory = SchemaFamily(rawValue: "directory")
    public static let xLaunch = SchemaFamily(rawValue: "x_launch")
    public static let perk = SchemaFamily(rawValue: "perk")
    public static let ambassador = SchemaFamily(rawValue: "ambassador")
    public static let post = SchemaFamily(rawValue: "post")
    public static let ugc = SchemaFamily(rawValue: "ugc")
    public static let angel = SchemaFamily(rawValue: "angel")
}

/// Which plans can read all of a dataset.
///
/// The API can add new values, which arrive as they are in `rawValue`.
public struct Access: RawRepresentable, Codable, Sendable, Hashable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    public var description: String { rawValue }

    /// Open to every plan, within its rows of the month.
    public static let free = Access(rawValue: "free")
    /// The Free plan gets 25 rows.
    public static let paid = Access(rawValue: "paid")
}

/// Summary metadata for a dataset returned by `GET /v1/datasets`.
public struct DatasetSummary: Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let description: String
    public let schemaFamily: SchemaFamily
    public let access: Access
    public let fields: [String]
    public let updatedAt: String

    public init(
        id: String,
        title: String,
        description: String,
        schemaFamily: SchemaFamily,
        access: Access,
        fields: [String],
        updatedAt: String
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.schemaFamily = schemaFamily
        self.access = access
        self.fields = fields
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case schemaFamily = "schema_family"
        case access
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
    public let schemaFamily: SchemaFamily
    public let access: Access
    public let updatedAt: String
    public let fields: [FieldDescriptor]

    public init(
        dataset: String,
        title: String,
        description: String,
        schemaFamily: SchemaFamily,
        access: Access,
        updatedAt: String,
        fields: [FieldDescriptor]
    ) {
        self.dataset = dataset
        self.title = title
        self.description = description
        self.schemaFamily = schemaFamily
        self.access = access
        self.updatedAt = updatedAt
        self.fields = fields
    }

    enum CodingKeys: String, CodingKey {
        case dataset
        case title
        case description
        case schemaFamily = "schema_family"
        case access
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
    public let category: String?
    public let costText: String?
    public let previousMonthVisits: Int?
    public let twoMonthsAgoVisits: Int?
    public let trafficMonth: String?
    public let trafficTrendPct: Double?
    public let aiTrafficPct: Double?
    public let topCountry: String?
    public let globalRank: Int?
    public let metricsFor: String?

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
        monthlyVisits: Int? = nil,
        category: String? = nil,
        costText: String? = nil,
        previousMonthVisits: Int? = nil,
        twoMonthsAgoVisits: Int? = nil,
        trafficMonth: String? = nil,
        trafficTrendPct: Double? = nil,
        aiTrafficPct: Double? = nil,
        topCountry: String? = nil,
        globalRank: Int? = nil,
        metricsFor: String? = nil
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
        self.category = category
        self.costText = costText
        self.previousMonthVisits = previousMonthVisits
        self.twoMonthsAgoVisits = twoMonthsAgoVisits
        self.trafficMonth = trafficMonth
        self.trafficTrendPct = trafficTrendPct
        self.aiTrafficPct = aiTrafficPct
        self.topCountry = topCountry
        self.globalRank = globalRank
        self.metricsFor = metricsFor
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
        case category
        case costText = "cost_text"
        case previousMonthVisits = "previous_month_visits"
        case twoMonthsAgoVisits = "two_months_ago_visits"
        case trafficMonth = "traffic_month"
        case trafficTrendPct = "traffic_trend_pct"
        case aiTrafficPct = "ai_traffic_pct"
        case topCountry = "top_country"
        case globalRank = "global_rank"
        case metricsFor = "metrics_for"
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
///
/// A page can have fewer rows than the limit and still have a `nextCursor`. That happens when
/// the rows of the month run out: the next call then throws `.paymentRequired` with code
/// `row_limit_reached`.
public struct TypedQueryResponse<Row: Decodable & Sendable>: Decodable, Sendable {
    public let rows: [Row]
    public let nextCursor: String?
    /// `true` when the Free plan sees only 25 rows of this dataset.
    public let previewLimited: Bool

    public init(rows: [Row], nextCursor: String?, previewLimited: Bool = false) {
        self.rows = rows
        self.nextCursor = nextCursor
        self.previewLimited = previewLimited
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            rows: try container.decode([Row].self, forKey: .rows),
            nextCursor: try container.decodeIfPresent(String.self, forKey: .nextCursor),
            previewLimited: try container.decodeIfPresent(Bool.self, forKey: .previewLimited) ?? false
        )
    }

    enum CodingKeys: String, CodingKey {
        case rows
        case nextCursor = "next_cursor"
        case previewLimited = "preview_limited"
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
    /// 15 minutes after the export was made. The link also stops after 3 downloads.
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
    let resetsAt: String?

    enum CodingKeys: String, CodingKey {
        case error
        case message
        case checkoutURL = "checkout_url"
        case resetsAt = "resets_at"
    }
}
