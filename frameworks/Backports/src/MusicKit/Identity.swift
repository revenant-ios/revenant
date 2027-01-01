import Foundation

@frozen public struct MusicItemID: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible, Codable {

    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    public var description: String { rawValue }

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public protocol MusicItem: Sendable {
    var id: MusicItemID { get }
}

public protocol FilterableMusicItem: MusicItem {
    associatedtype FilterType
}

public protocol PlayableMusicItem: MusicItem {
    var playParameters: PlayParameters? { get }
}
