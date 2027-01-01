import Foundation
import CoreGraphics

protocol RevenantResourceAttributes: Codable, Hashable, Sendable {
    static var resourceType: String { get }
    init()
}

protocol RevenantResourceLinks: Codable, Hashable, Sendable {
    init()
}

struct RevenantNoLinks: RevenantResourceLinks {
    init() {}
    init(from decoder: any Decoder) throws {}
    func encode(to encoder: any Encoder) throws {}
}

struct RevenantKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init(_ stringValue: String) {
        self.stringValue = stringValue
    }

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }
}

struct RevenantLinkReader {

    private let relationships: KeyedDecodingContainer<RevenantKey>?
    private let views: KeyedDecodingContainer<RevenantKey>?

    init(_ decoder: any Decoder) throws {
        let root = try decoder.container(keyedBy: RevenantKey.self)
        relationships = try RevenantLinkReader.section("relationships", in: root)
        views = try RevenantLinkReader.section("views", in: root)
    }

    private static func section(_ name: String, in root: KeyedDecodingContainer<RevenantKey>) throws -> KeyedDecodingContainer<RevenantKey>? {
        guard root.contains(RevenantKey(name)) else { return nil }
        return try root.nestedContainer(keyedBy: RevenantKey.self, forKey: RevenantKey(name))
    }

    func relation<T: Decodable>(_ name: String, _ type: T.Type) throws -> T? {
        try RevenantLinkReader.value(name, type, in: relationships)
    }

    func view<T: Decodable>(_ name: String, _ type: T.Type) throws -> T? {
        try RevenantLinkReader.value(name, type, in: views)
    }

    private static func value<T: Decodable>(_ name: String, _ type: T.Type, in section: KeyedDecodingContainer<RevenantKey>?) throws -> T? {
        guard let section, section.contains(RevenantKey(name)) else { return nil }
        return try section.decodeIfPresent(T.self, forKey: RevenantKey(name))
    }
}

struct RevenantAnyEncodable: Encodable {
    let value: any Encodable

    func encode(to encoder: any Encoder) throws {
        try value.encode(to: encoder)
    }
}

struct RevenantLinkWriter {

    static func write(relations: [(String, (any Encodable)?)], views: [(String, (any Encodable)?)], to encoder: any Encoder) throws {
        var root = encoder.container(keyedBy: RevenantKey.self)
        try write(relations, section: "relationships", in: &root)
        try write(views, section: "views", in: &root)
    }

    private static func write(_ values: [(String, (any Encodable)?)], section: String, in root: inout KeyedEncodingContainer<RevenantKey>) throws {
        let present = values.filter { $0.1 != nil }
        guard !present.isEmpty else { return }
        var container = root.nestedContainer(keyedBy: RevenantKey.self, forKey: RevenantKey(section))
        for (name, value) in present {
            try container.encode(RevenantAnyEncodable(value: value!), forKey: RevenantKey(name))
        }
    }
}

struct RevenantLibraryFields: Hashable, Sendable {
    var libraryAddedDate: Date?
    var lastPlayedDate: Date?
    var playCount: Int?
    var downloaded: Bool = true
}

struct RevenantResource<Attributes: RevenantResourceAttributes, Links: RevenantResourceLinks>: Codable, Hashable, Sendable {

    let id: MusicItemID
    let attributes: Attributes
    let links: Links
    var library: RevenantLibraryFields

    init(id: MusicItemID, attributes: Attributes, links: Links = Links(), library: RevenantLibraryFields = RevenantLibraryFields()) {
        self.id = id
        self.attributes = attributes
        self.links = links
        self.library = library
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, attributes
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(MusicItemID.self, forKey: .id)
        attributes = try container.decodeIfPresent(Attributes.self, forKey: .attributes) ?? Attributes()
        links = try Links(from: decoder)
        library = RevenantLibraryFields()
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(Attributes.resourceType, forKey: .type)
        try container.encode(attributes, forKey: .attributes)
        try links.encode(to: encoder)
    }
}

enum RevenantDate {

    static func parse(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        for format in ["yyyy-MM-dd'T'HH:mm:ssXXXXX", "yyyy-MM-dd"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = format
            if let date = formatter.date(from: text) {
                return date
            }
        }
        return nil
    }

    static func url(_ text: String?) -> URL? {
        guard let text else { return nil }
        return URL(string: text)
    }
}

public struct Artwork: Equatable, Hashable, Sendable, Codable {

    let attributes: ArtworkAttributes

    init(attributes: ArtworkAttributes) {
        self.attributes = attributes
    }

    public var alternateText: String? { attributes.alt }
    public var maximumWidth: Int { attributes.width ?? 0 }
    public var maximumHeight: Int { attributes.height ?? 0 }

    public var backgroundColor: CGColor? { RevenantColor.color(attributes.bgColor) }
    public var primaryTextColor: CGColor? { RevenantColor.color(attributes.textColor1) }
    public var secondaryTextColor: CGColor? { RevenantColor.color(attributes.textColor2) }
    public var tertiaryTextColor: CGColor? { RevenantColor.color(attributes.textColor3) }
    public var quaternaryTextColor: CGColor? { RevenantColor.color(attributes.textColor4) }

    public func url(width: Int, height: Int) -> URL? {
        guard let template = attributes.url else { return nil }
        let filled = template
            .replacingOccurrences(of: "{w}", with: String(width))
            .replacingOccurrences(of: "{h}", with: String(height))
            .replacingOccurrences(of: "{", with: "%7B")
            .replacingOccurrences(of: "}", with: "%7D")
        return URL(string: filled)
    }

    public init(from decoder: any Decoder) throws {
        attributes = try ArtworkAttributes(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try attributes.encode(to: encoder)
    }
}

struct ArtworkAttributes: Codable, Hashable, Sendable {
    var alt: String?
    var width: Int?
    var height: Int?
    var url: String?
    var bgColor: String?
    var textColor1: String?
    var textColor2: String?
    var textColor3: String?
    var textColor4: String?
}

enum RevenantColor {

    static func color(_ hex: String?) -> CGColor? {
        guard let hex, hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        let red = CGFloat((value >> 16) & 0xFF) / 255
        let green = CGFloat((value >> 8) & 0xFF) / 255
        let blue = CGFloat(value & 0xFF) / 255
        return CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [red, green, blue, 1])
    }
}

public struct EditorialNotes: Equatable, Hashable, Sendable, Codable {
    public let short: String?
    public let standard: String?
    public let name: String?
    public let tagline: String?

    public var description: String {
        "EditorialNotes(short: \(short ?? ""), standard: \(standard ?? ""), name: \(name ?? ""), tagline: \(tagline ?? ""))"
    }
}

public struct PreviewAsset: Equatable, Hashable, Sendable, Codable {
    public let artwork: Artwork?
    public let url: URL?
    public let hlsURL: URL?

    private enum CodingKeys: String, CodingKey {
        case artwork, url, hlsURL = "hlsUrl"
    }
}

public struct PlayParameters: Equatable, Hashable, Sendable, Codable {
    let id: String
    let kind: String?
    let isLibrary: Bool?
    let catalogID: MusicItemID?
    let libraryID: MusicItemID?
    let deviceLocalID: String?

    private enum CodingKeys: String, CodingKey {
        case id, kind, isLibrary, catalogID = "catalogId", libraryID = "libraryId", deviceLocalID = "deviceLocalId"
    }
}

public enum ContentRating: Equatable, Hashable, Sendable, Codable {
    case clean
    case explicit

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "clean": self = .clean
        case "explicit": self = .explicit
        default:
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Cannot initialize ContentRating from invalid String value \(raw)"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(self == .clean ? "clean" : "explicit")
    }
}

public enum AudioVariant: CaseIterable, Equatable, Hashable, Sendable, Codable, CustomStringConvertible {
    case dolbyAtmos
    case dolbyAudio
    case lossless
    case highResolutionLossless
    case lossyStereo
    case spatialAudio

    public static var allCases: [AudioVariant] {
        [.dolbyAtmos, .dolbyAudio, .lossless, .highResolutionLossless, .lossyStereo, .spatialAudio]
    }

    private static let names: [(AudioVariant, String)] = [
        (.dolbyAtmos, "dolby-atmos"),
        (.dolbyAudio, "dolby-audio"),
        (.lossless, "lossless"),
        (.highResolutionLossless, "hi-res-lossless"),
        (.lossyStereo, "lossy-stereo"),
        (.spatialAudio, "spatial-audio"),
    ]

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let variant = AudioVariant.names.first(where: { $0.1 == raw })?.0 else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Cannot initialize AudioVariant from invalid String value \(raw)"))
        }
        self = variant
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(AudioVariant.names.first(where: { $0.0 == self })?.1 ?? "")
    }

    public var description: String {
        switch self {
        case .dolbyAtmos: return ".dolbyAtmos"
        case .dolbyAudio: return ".dolbyAudio"
        case .lossless: return ".lossless"
        case .highResolutionLossless: return ".highResolutionLossless"
        case .lossyStereo: return ".lossyStereo"
        case .spatialAudio: return ".spatialAudio"
        }
    }
}
