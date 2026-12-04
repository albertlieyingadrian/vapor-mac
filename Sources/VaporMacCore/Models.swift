import Foundation

/// Build and distribution metadata for Vapor for macOS.
public enum VaporMacVersion {
    public static let current = "0.1.0"
    public static let buildNumber = "1"
    public static let sparklePublicKey = "q3Sn8WkrC5wZWxnaTYiCt/EMw2ioJXjHJ+vm21jgf2Q="
}

/// Response payload for `GET /v1/health`.
public struct HealthResponse: Codable, Equatable, Hashable, Sendable {
    public let status: String
    public let version: String

    public init(status: String, version: String) {
        self.status = status
        self.version = version
    }
}

/// Supported AI coding agent providers, with forward-compatible decoding for unknown values.
public enum ProviderKind: Equatable, Hashable, Sendable {
    case claude
    case codex
    case antigravity
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .claude: return "claude"
        case .codex: return "codex"
        case .antigravity: return "antigravity"
        case .unknown(let value): return value
        }
    }

    public var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .unknown(let value): return value.capitalized
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "claude": self = .claude
        case "codex": self = .codex
        case "antigravity": self = .antigravity
        default: self = .unknown(rawValue)
        }
    }
}

extension ProviderKind: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self.init(rawValue: raw)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Logical model tier used for fallback decisions, with forward-compatible decoding.
public enum ModelTier: Equatable, Hashable, Sendable {
    case frontier
    case standard
    case hydrogen
    case unknown(String)

    public var rawValue: String {
        switch self {
        case .frontier: return "frontier"
        case .standard: return "standard"
        case .hydrogen: return "hydrogen"
        case .unknown(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "frontier": self = .frontier
        case "standard": self = .standard
        case "hydrogen": self = .hydrogen
        default: self = .unknown(rawValue)
        }
    }
}

extension ModelTier: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self.init(rawValue: raw)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Current operational readiness of an account in the pool (externally tagged serde enum).
public enum AccountReadiness: Equatable, Hashable, Sendable {
    case ready
    case signedOut
    case limited(resetsAtSecs: UInt64?, reason: String)
    case held(reason: String)
    case unknown(String)

    public var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    public var isLimited: Bool {
        if case .limited = self { return true }
        return false
    }

    public var isHeld: Bool {
        if case .held = self { return true }
        return false
    }

    public var isSignedOut: Bool {
        if case .signedOut = self { return true }
        return false
    }

    public var needsAttention: Bool {
        switch self {
        case .limited, .signedOut:
            return true
        case .ready, .held, .unknown:
            return false
        }
    }

    public var displayLabel: String {
        switch self {
        case .ready: return "Ready"
        case .signedOut: return "Signed Out"
        case .limited: return "Limited"
        case .held: return "Held"
        case .unknown(let tag): return tag.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

extension AccountReadiness: Codable {
    private struct DynamicCodingKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }

        init?(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            return nil
        }
    }

    private struct LimitedPayload: Codable {
        let resetsAtSecs: UInt64?
        let reason: String

        enum CodingKeys: String, CodingKey {
            case resetsAtSecs = "resets_at_secs"
            case reason
        }
    }

    private struct HeldPayload: Codable {
        let reason: String
    }

    public init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let tag = try? single.decode(String.self) {
            switch tag {
            case "ready":
                self = .ready
            case "signed_out":
                self = .signedOut
            default:
                self = .unknown(tag)
            }
            return
        }

        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        guard let firstKey = container.allKeys.first else {
            self = .unknown("empty")
            return
        }

        switch firstKey.stringValue {
        case "limited":
            let payload = try container.decode(LimitedPayload.self, forKey: firstKey)
            self = .limited(resetsAtSecs: payload.resetsAtSecs, reason: payload.reason)
        case "held":
            let payload = try container.decode(HeldPayload.self, forKey: firstKey)
            self = .held(reason: payload.reason)
        default:
            self = .unknown(firstKey.stringValue)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .ready:
            var container = encoder.singleValueContainer()
            try container.encode("ready")
        case .signedOut:
            var container = encoder.singleValueContainer()
            try container.encode("signed_out")
        case .limited(let resetsAtSecs, let reason):
            var container = encoder.container(keyedBy: DynamicCodingKey.self)
            let key = DynamicCodingKey(stringValue: "limited")!
            try container.encode(LimitedPayload(resetsAtSecs: resetsAtSecs, reason: reason), forKey: key)
        case .held(let reason):
            var container = encoder.container(keyedBy: DynamicCodingKey.self)
            let key = DynamicCodingKey(stringValue: "held")!
            try container.encode(HeldPayload(reason: reason), forKey: key)
        case .unknown(let tag):
            var container = encoder.singleValueContainer()
            try container.encode(tag)
        }
    }
}

/// Usage reading for a single rolling quota window (e.g., 5-hour or 7-day).
public struct QuotaWindow: Codable, Equatable, Hashable, Sendable {
    /// Usage in basis points (`0...10_000`, where `10_000` = `100.00%`).
    public let used: UInt16
    /// Unix epoch seconds when this window resets, if known.
    public let resetsAtSecs: UInt64?
    /// Window length in seconds (e.g., `18_000` for 5h, `604_800` for 7d).
    public let windowSecs: UInt64

    /// Usage percentage (`0.0...100.0`).
    public var percentUsed: Double {
        Double(used) / 100.0
    }

    public var clampedFractionUsed: Double {
        min(1.0, max(0.0, Double(used) / 10_000.0))
    }

    enum CodingKeys: String, CodingKey {
        case used
        case resetsAtSecs = "resets_at_secs"
        case windowSecs = "window_secs"
    }

    public init(used: UInt16, resetsAtSecs: UInt64?, windowSecs: UInt64) {
        self.used = used
        self.resetsAtSecs = resetsAtSecs
        self.windowSecs = windowSecs
    }
}

/// Named quota pool (used especially by Antigravity model groups).
public struct QuotaGroup: Codable, Equatable, Hashable, Sendable {
    public let name: String
    public let models: [String]
    public let fiveHour: QuotaWindow?
    public let weekly: QuotaWindow?

    enum CodingKeys: String, CodingKey {
        case name
        case models
        case fiveHour = "five_hour"
        case weekly
    }

    public init(name: String, models: [String], fiveHour: QuotaWindow?, weekly: QuotaWindow?) {
        self.name = name
        self.models = models
        self.fiveHour = fiveHour
        self.weekly = weekly
    }
}

/// Point-in-time usage observation for an account.
public struct UsageSnapshot: Codable, Equatable, Hashable, Sendable {
    public let observedAtSecs: UInt64
    public let fiveHour: QuotaWindow?
    public let weekly: QuotaWindow?
    public let groups: [QuotaGroup]
    public let earnedResetAvailable: Bool

    enum CodingKeys: String, CodingKey {
        case observedAtSecs = "observed_at_secs"
        case fiveHour = "five_hour"
        case weekly
        case groups
        case earnedResetAvailable = "earned_reset_available"
    }

    public init(
        observedAtSecs: UInt64,
        fiveHour: QuotaWindow? = nil,
        weekly: QuotaWindow? = nil,
        groups: [QuotaGroup] = [],
        earnedResetAvailable: Bool = false
    ) {
        self.observedAtSecs = observedAtSecs
        self.fiveHour = fiveHour
        self.weekly = weekly
        self.groups = groups
        self.earnedResetAvailable = earnedResetAvailable
    }
}

/// Enrolled account metadata stored in `vapord`.
public struct AccountRecord: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let provider: ProviderKind
    public let pinnedHost: String?
    public let configDir: String?
    public var readiness: AccountReadiness
    public var usage: UsageSnapshot?
    public var activeSessions: UInt32
    public var activeFrontierSessions: UInt32
    public let supportsImages: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case label
        case provider
        case pinnedHost = "pinned_host"
        case configDir = "config_dir"
        case readiness
        case usage
        case activeSessions = "active_sessions"
        case activeFrontierSessions = "active_frontier_sessions"
        case supportsImages = "supports_images"
    }

    public init(
        id: String,
        label: String,
        provider: ProviderKind,
        pinnedHost: String? = nil,
        configDir: String? = nil,
        readiness: AccountReadiness,
        usage: UsageSnapshot? = nil,
        activeSessions: UInt32 = 0,
        activeFrontierSessions: UInt32 = 0,
        supportsImages: Bool = true
    ) {
        self.id = id
        self.label = label
        self.provider = provider
        self.pinnedHost = pinnedHost
        self.configDir = configDir
        self.readiness = readiness
        self.usage = usage
        self.activeSessions = activeSessions
        self.activeFrontierSessions = activeFrontierSessions
        self.supportsImages = supportsImages
    }
}

/// Active lease binding a session on a host to a pooled account.
public struct Lease: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let token: UInt64
    public let sessionId: String
    public let hostId: String
    public let accountId: String
    public let provider: ProviderKind
    public let tier: ModelTier
    public let acquiredAtSecs: UInt64
    public let expiresAtSecs: UInt64

    public var id: UInt64 { token }

    enum CodingKeys: String, CodingKey {
        case token
        case sessionId = "session_id"
        case hostId = "host_id"
        case accountId = "account_id"
        case provider
        case tier
        case acquiredAtSecs = "acquired_at_secs"
        case expiresAtSecs = "expires_at_secs"
    }

    public init(
        token: UInt64,
        sessionId: String,
        hostId: String,
        accountId: String,
        provider: ProviderKind,
        tier: ModelTier,
        acquiredAtSecs: UInt64,
        expiresAtSecs: UInt64
    ) {
        self.token = token
        self.sessionId = sessionId
        self.hostId = hostId
        self.accountId = accountId
        self.provider = provider
        self.tier = tier
        self.acquiredAtSecs = acquiredAtSecs
        self.expiresAtSecs = expiresAtSecs
    }
}

/// Pool snapshot returned by `vapord` over HTTP/UDS or pushed over WebSocket.
public struct PoolSnapshot: Codable, Equatable, Hashable, Sendable {
    public let generatedAtSecs: UInt64
    public let accounts: [AccountRecord]
    public let leases: [Lease]
    public let metadata: [String: String]

    enum CodingKeys: String, CodingKey {
        case generatedAtSecs = "generated_at_secs"
        case accounts
        case leases
        case metadata
    }

    public init(
        generatedAtSecs: UInt64,
        accounts: [AccountRecord] = [],
        leases: [Lease] = [],
        metadata: [String: String] = [:]
    ) {
        self.generatedAtSecs = generatedAtSecs
        self.accounts = accounts
        self.leases = leases
        self.metadata = metadata
    }
}

/// Durable receipt emitted once an in-place swap commits.
public struct HandoffReceipt: Codable, Equatable, Hashable, Sendable {
    public let sessionId: String
    public let swapEpoch: UInt64
    public let fromAccount: String
    public let toAccount: String
    public let toProvider: ProviderKind
    public let committedAtSecs: UInt64

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case swapEpoch = "swap_epoch"
        case fromAccount = "from_account"
        case toAccount = "to_account"
        case toProvider = "to_provider"
        case committedAtSecs = "committed_at_secs"
    }

    public init(
        sessionId: String,
        swapEpoch: UInt64,
        fromAccount: String,
        toAccount: String,
        toProvider: ProviderKind,
        committedAtSecs: UInt64
    ) {
        self.sessionId = sessionId
        self.swapEpoch = swapEpoch
        self.fromAccount = fromAccount
        self.toAccount = toAccount
        self.toProvider = toProvider
        self.committedAtSecs = committedAtSecs
    }
}

/// Response returned by `POST /v1/accounts/{id}/claim-reset`.
public struct ClaimResetResponse: Codable, Equatable, Hashable, Sendable {
    public let accountId: String
    public let provider: ProviderKind
    public let status: String
    public let reason: String?
    public let claimUrl: String?
    public let source: String

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id"
        case provider
        case status
        case reason
        case claimUrl = "claim_url"
        case source
    }

    public init(
        accountId: String,
        provider: ProviderKind,
        status: String,
        reason: String?,
        claimUrl: String?,
        source: String
    ) {
        self.accountId = accountId
        self.provider = provider
        self.status = status
        self.reason = reason
        self.claimUrl = claimUrl
        self.source = source
    }
}

/// Response payload for `POST /v1/accounts/import`.
public struct ImportAccountsResponse: Codable, Equatable, Hashable, Sendable {
    public let imported: [AccountRecord]
    public let skipped: [String]

    public init(imported: [AccountRecord], skipped: [String]) {
        self.imported = imported
        self.skipped = skipped
    }
}

/// Response payload for `DELETE /v1/accounts/{id}`.
public struct DeleteAccountResponse: Codable, Equatable, Hashable, Sendable {
    public let removed: Bool
    public let revokedLeases: UInt32

    enum CodingKeys: String, CodingKey {
        case removed
        case revokedLeases = "revoked_leases"
    }

    public init(removed: Bool, revokedLeases: UInt32) {
        self.removed = removed
        self.revokedLeases = revokedLeases
    }
}

/// Error payload returned with `409 Conflict` from `DELETE /v1/accounts/{id}`.
public struct DeleteAccountConflict: Codable, Equatable, Hashable, Sendable {
    public let error: String
    public let activeSessions: UInt32

    enum CodingKeys: String, CodingKey {
        case error
        case activeSessions = "active_sessions"
    }

    public init(error: String, activeSessions: UInt32) {
        self.error = error
        self.activeSessions = activeSessions
    }
}

/// Request payload for `POST /v1/accounts/{id}/hold`.
public struct HoldAccountRequest: Codable, Equatable, Hashable, Sendable {
    public let reason: String?

    public init(reason: String? = nil) {
        self.reason = reason
    }
}

/// Push events streamed over `vapord`'s WebSocket endpoint (`/v1/events`).
/// Internally tagged by `"type"` with flattened struct variants.
public enum PoolEvent: Equatable, Hashable, Sendable {
    case snapshot(PoolSnapshot)
    case leaseAcquired(Lease)
    case leaseReleased(token: UInt64, sessionId: String)
    case accountUpdated(AccountRecord)
    case usageObserved(accountId: String, provider: ProviderKind, usage: UsageSnapshot)
    case sessionStarted(
        sessionId: String,
        accountId: String,
        provider: ProviderKind,
        cwd: String,
        startedAtSecs: UInt64
    )
    case sessionEnded(
        sessionId: String,
        accountId: String,
        provider: ProviderKind,
        cwd: String,
        exitCode: Int32,
        transcriptPath: String?,
        durationSecs: UInt64
    )
    case limitHit(sessionId: String, accountId: String, provider: ProviderKind, reason: String)
    case handoffCommitted(HandoffReceipt)
    case resetEligible(accountId: String, provider: ProviderKind, claimUrl: String?)
    case unknown(String)

    public var eventTypeName: String {
        switch self {
        case .snapshot: return "snapshot"
        case .leaseAcquired: return "lease_acquired"
        case .leaseReleased: return "lease_released"
        case .accountUpdated: return "account_updated"
        case .usageObserved: return "usage_observed"
        case .sessionStarted: return "session_started"
        case .sessionEnded: return "session_ended"
        case .limitHit: return "limit_hit"
        case .handoffCommitted: return "handoff_committed"
        case .resetEligible: return "reset_eligible"
        case .unknown(let name): return name
        }
    }
}

extension PoolEvent: Codable {
    private enum CodingKeys: String, CodingKey {
        case type
        case token
        case sessionId = "session_id"
        case accountId = "account_id"
        case provider
        case usage
        case cwd
        case startedAtSecs = "started_at_secs"
        case exitCode = "exit_code"
        case transcriptPath = "transcript_path"
        case durationSecs = "duration_secs"
        case reason
        case claimUrl = "claim_url"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let typeName = try container.decode(String.self, forKey: .type)

        switch typeName {
        case "snapshot":
            self = .snapshot(try PoolSnapshot(from: decoder))
        case "lease_acquired":
            self = .leaseAcquired(try Lease(from: decoder))
        case "lease_released":
            let token = try container.decode(UInt64.self, forKey: .token)
            let sessionId = try container.decode(String.self, forKey: .sessionId)
            self = .leaseReleased(token: token, sessionId: sessionId)
        case "account_updated":
            self = .accountUpdated(try AccountRecord(from: decoder))
        case "usage_observed":
            let accountId = try container.decode(String.self, forKey: .accountId)
            let provider = try container.decode(ProviderKind.self, forKey: .provider)
            let usage = try container.decode(UsageSnapshot.self, forKey: .usage)
            self = .usageObserved(accountId: accountId, provider: provider, usage: usage)
        case "session_started":
            let sessionId = try container.decode(String.self, forKey: .sessionId)
            let accountId = try container.decode(String.self, forKey: .accountId)
            let provider = try container.decode(ProviderKind.self, forKey: .provider)
            let cwd = try container.decode(String.self, forKey: .cwd)
            let startedAtSecs = try container.decode(UInt64.self, forKey: .startedAtSecs)
            self = .sessionStarted(
                sessionId: sessionId,
                accountId: accountId,
                provider: provider,
                cwd: cwd,
                startedAtSecs: startedAtSecs
            )
        case "session_ended":
            let sessionId = try container.decode(String.self, forKey: .sessionId)
            let accountId = try container.decode(String.self, forKey: .accountId)
            let provider = try container.decode(ProviderKind.self, forKey: .provider)
            let cwd = try container.decode(String.self, forKey: .cwd)
            let exitCode = try container.decode(Int32.self, forKey: .exitCode)
            let transcriptPath = try container.decodeIfPresent(String.self, forKey: .transcriptPath)
            let durationSecs = try container.decode(UInt64.self, forKey: .durationSecs)
            self = .sessionEnded(
                sessionId: sessionId,
                accountId: accountId,
                provider: provider,
                cwd: cwd,
                exitCode: exitCode,
                transcriptPath: transcriptPath,
                durationSecs: durationSecs
            )
        case "limit_hit":
            let sessionId = try container.decode(String.self, forKey: .sessionId)
            let accountId = try container.decode(String.self, forKey: .accountId)
            let provider = try container.decode(ProviderKind.self, forKey: .provider)
            let reason = try container.decode(String.self, forKey: .reason)
            self = .limitHit(sessionId: sessionId, accountId: accountId, provider: provider, reason: reason)
        case "handoff_committed":
            self = .handoffCommitted(try HandoffReceipt(from: decoder))
        case "reset_eligible":
            let accountId = try container.decode(String.self, forKey: .accountId)
            let provider = try container.decode(ProviderKind.self, forKey: .provider)
            let claimUrl = try container.decodeIfPresent(String.self, forKey: .claimUrl)
            self = .resetEligible(accountId: accountId, provider: provider, claimUrl: claimUrl)
        default:
            self = .unknown(typeName)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(eventTypeName, forKey: .type)

        switch self {
        case .snapshot(let snapshot):
            try snapshot.encode(to: encoder)
        case .leaseAcquired(let lease):
            try lease.encode(to: encoder)
        case .leaseReleased(let token, let sessionId):
            try container.encode(token, forKey: .token)
            try container.encode(sessionId, forKey: .sessionId)
        case .accountUpdated(let account):
            try account.encode(to: encoder)
        case .usageObserved(let accountId, let provider, let usage):
            try container.encode(accountId, forKey: .accountId)
            try container.encode(provider, forKey: .provider)
            try container.encode(usage, forKey: .usage)
        case .sessionStarted(let sessionId, let accountId, let provider, let cwd, let startedAtSecs):
            try container.encode(sessionId, forKey: .sessionId)
            try container.encode(accountId, forKey: .accountId)
            try container.encode(provider, forKey: .provider)
            try container.encode(cwd, forKey: .cwd)
            try container.encode(startedAtSecs, forKey: .startedAtSecs)
        case .sessionEnded(let sessionId, let accountId, let provider, let cwd, let exitCode, let transcriptPath, let durationSecs):
            try container.encode(sessionId, forKey: .sessionId)
            try container.encode(accountId, forKey: .accountId)
            try container.encode(provider, forKey: .provider)
            try container.encode(cwd, forKey: .cwd)
            try container.encode(exitCode, forKey: .exitCode)
            try container.encode(transcriptPath, forKey: .transcriptPath)
            try container.encode(durationSecs, forKey: .durationSecs)
        case .limitHit(let sessionId, let accountId, let provider, let reason):
            try container.encode(sessionId, forKey: .sessionId)
            try container.encode(accountId, forKey: .accountId)
            try container.encode(provider, forKey: .provider)
            try container.encode(reason, forKey: .reason)
        case .handoffCommitted(let receipt):
            try receipt.encode(to: encoder)
        case .resetEligible(let accountId, let provider, let claimUrl):
            try container.encode(accountId, forKey: .accountId)
            try container.encode(provider, forKey: .provider)
            try container.encode(claimUrl, forKey: .claimUrl)
        case .unknown:
            break
        }
    }
}
