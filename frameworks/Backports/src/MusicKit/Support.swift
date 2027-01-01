import Foundation
import CoreGraphics

protocol RevenantResourceAttributes: Codable, Hashable, Sendable {
    static var resourceType: String { get }
    init()
}

struct RevenantResource<Attributes: RevenantResourceAttributes>: Codable, Hashable, Sendable {

    let id: MusicItemID
    let attributes: Attributes

    init(id: MusicItemID, attributes: Attributes) {
        self.id = id
        self.attributes = attributes
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, attributes
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(MusicItemID.self, forKey: .id)
        attributes = try container.decodeIfPresent(Attributes.self, forKey: .attributes) ?? Attributes()
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(Attributes.resourceType, forKey: .type)
        try container.encode(attributes, forKey: .attributes)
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

    private let attributes: ArtworkAttributes

    init(attributes: ArtworkAttributes) {
        self.attributes = attributes
    }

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
