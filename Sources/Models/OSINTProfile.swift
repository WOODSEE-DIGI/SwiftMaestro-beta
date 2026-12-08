import Foundation

// MARK: - OSINT Entity Types

/// A discrete piece of information discovered during an OSINT investigation.
enum OSINTEntityType: String, Codable, CaseIterable, Identifiable, Sendable {
    case name
    case alias
    case account
    case email
    case phone
    case address
    case location
    case organization
    case website
    case image
    case document
    case relationship
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .name: return "Name"
        case .alias: return "Alias"
        case .account: return "Account"
        case .email: return "Email"
        case .phone: return "Phone"
        case .address: return "Address"
        case .location: return "Location"
        case .organization: return "Organization"
        case .website: return "Website"
        case .image: return "Image"
        case .document: return "Document"
        case .relationship: return "Relationship"
        case .other: return "Other"
        }
    }

    var icon: String {
        switch self {
        case .name: return "person.text.rectangle"
        case .alias: return "person.crop.rectangle"
        case .account: return "at.circle"
        case .email: return "envelope"
        case .phone: return "phone"
        case .address: return "house"
        case .location: return "mappin.and.ellipse"
        case .organization: return "building.2"
        case .website: return "globe"
        case .image: return "photo"
        case .document: return "doc.text"
        case .relationship: return "person.2"
        case .other: return "questionmark.circle"
        }
    }
}

// MARK: - Verification Status

/// Investigator-controlled confidence in a finding.
/// - `unverified`: freshly discovered, awaiting review.
/// - `accepted`: confirmed by the investigator and used to steer further search.
/// - `rejected`: false positive or irrelevant; ignored by the agent.
/// - `unsure`: possible lead but needs more evidence.
enum OSINTVerificationStatus: String, Codable, CaseIterable, Sendable {
    case unverified
    case accepted
    case rejected
    case unsure

    var displayName: String {
        switch self {
        case .unverified: return "Unverified"
        case .accepted: return "Accepted"
        case .rejected: return "Rejected"
        case .unsure: return "Unsure"
        }
    }

    var colorName: String {
        switch self {
        case .unverified: return "yellow"
        case .accepted: return "green"
        case .rejected: return "red"
        case .unsure: return "orange"
        }
    }
}

// MARK: - Subject kind

/// The kind of subject a profile describes. Profiles start generic so the
/// investigator can fill in whatever they already know; the type only steers
/// defaults and prompt context, it never restricts which facts can be added.
enum OSINTSubjectKind: String, Codable, CaseIterable, Sendable {
    case unspecified
    case person
    case organization
    case company
    case cooperative
    case charity
    case religiousGroup
    case politicalGroup

    var displayName: String {
        switch self {
        case .unspecified: return "General"
        case .person: return "Person"
        case .organization: return "Organisation"
        case .company: return "Company"
        case .cooperative: return "Co-operative"
        case .charity: return "Charity"
        case .religiousGroup: return "Religious group"
        case .politicalGroup: return "Political group"
        }
    }

    var icon: String {
        switch self {
        case .unspecified: return "questionmark.circle"
        case .person: return "person.crop.circle"
        case .organization: return "building.2"
        case .company: return "building.2"
        case .cooperative: return "person.3"
        case .charity: return "heart.circle"
        case .religiousGroup: return "building.columns"
        case .politicalGroup: return "flag"
        }
    }
}

// MARK: - Profile Finding

/// One finding in an OSINT subject profile.
struct OSINTProfileFinding: Codable, Identifiable, Hashable, Sendable {
    /// Marks a fact typed in by the investigator rather than found by the agent.
    static let userProvidedSource = "user-provided"
    /// Marks an account opened at a canonical platform URL built from a handle.
    static let directURLSource = "direct profile URL"

    var id: UUID = UUID()
    /// What kind of information this is.
    var entityType: OSINTEntityType
    /// The actual value (username, email, address line, URL, etc.).
    var value: String
    /// Human-readable label or context, e.g. "Instagram — professional account".
    var label: String?
    /// Where this was found.
    var source: String
    /// Direct URL to the source, when available.
    var sourceURL: String?
    /// Model-estimated confidence before investigator review.
    var confidence: OSINTConfidence
    /// Investigator review status.
    var verificationStatus: OSINTVerificationStatus
    /// Free-form notes from the agent or investigator.
    var notes: String?
    /// When the finding was recorded.
    var timestamp: Date
    /// IDs of related findings (e.g. an account linked to an email).
    var relatedFindingIDs: [UUID]

    init(
        id: UUID = UUID(),
        entityType: OSINTEntityType,
        value: String,
        label: String? = nil,
        source: String,
        sourceURL: String? = nil,
        confidence: OSINTConfidence = .medium,
        verificationStatus: OSINTVerificationStatus = .unverified,
        notes: String? = nil,
        timestamp: Date = Date(),
        relatedFindingIDs: [UUID] = []
    ) {
        self.id = id
        self.entityType = entityType
        self.value = value
        self.label = label
        self.source = source
        self.sourceURL = sourceURL
        self.confidence = confidence
        self.verificationStatus = verificationStatus
        self.notes = notes
        self.timestamp = timestamp
        self.relatedFindingIDs = relatedFindingIDs
    }
}

// MARK: - Confidence

enum OSINTConfidence: String, Codable, CaseIterable, Sendable {
    case high
    case medium
    case low

    var displayName: String {
        switch self {
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Low"
        }
    }
}

// MARK: - Profile

/// A collection of findings about one OSINT subject. Multiple profiles can be
/// stored per agent; one is designated as the "active" profile that receives
/// new findings and is injected into the agent's system prompt.
struct OSINTProfile: Codable, Identifiable, Sendable, Equatable {
    var id: UUID
    /// Optional subject name — the agent can set this when it identifies the target.
    var subjectName: String?
    /// Person / organisation / still unspecified. Defaults to generic so a
    /// blank profile can be used for either kind of subject.
    var subjectKind: OSINTSubjectKind
    var findings: [OSINTProfileFinding]
    var createdAt: Date
    var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, subjectName, subjectKind, findings, createdAt, updatedAt
    }

    init(
        id: UUID = UUID(),
        subjectName: String? = nil,
        subjectKind: OSINTSubjectKind = .unspecified,
        findings: [OSINTProfileFinding] = []
    ) {
        self.id = id
        self.subjectName = subjectName
        self.subjectKind = subjectKind
        self.findings = findings
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    /// Profiles saved before `subjectKind` existed must still load — decoding
    /// the missing key with a default keeps every existing investigation intact.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        subjectName = try container.decodeIfPresent(String.self, forKey: .subjectName)
        subjectKind = try container.decodeIfPresent(OSINTSubjectKind.self, forKey: .subjectKind) ?? .unspecified
        findings = try container.decodeIfPresent([OSINTProfileFinding].self, forKey: .findings) ?? []
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

// MARK: - Per-agent profile container

/// Persistence wrapper for all profiles belonging to one agent, plus the active
/// profile id. This replaces the previous single-profile-per-agent file format.
struct OSINTProfileAgentContainer: Codable, Sendable {
    var profiles: [OSINTProfile]
    var activeProfileID: UUID?
}
