import Foundation

public struct MusicItemCollection<MusicItemType: MusicItem>: RandomAccessCollection, ExpressibleByArrayLiteral, Sendable, CustomStringConvertible, CustomDebugStringConvertible {

    public typealias Element = MusicItemType
    public typealias Index = Array<MusicItemType>.Index
    public typealias SubSequence = Array<MusicItemType>.SubSequence
    public typealias Indices = Array<MusicItemType>.Indices
    public typealias Iterator = IndexingIterator<MusicItemCollection<MusicItemType>>
    public typealias ArrayLiteralElement = MusicItemType

    private let items: [MusicItemType]
    private let nextHref: String?
    private let collectionTitle: String?

    private init(items: [MusicItemType], nextHref: String?, collectionTitle: String?) {
        self.items = items
        self.nextHref = nextHref
        self.collectionTitle = collectionTitle
    }

    init(revenantItems items: [MusicItemType], nextHref: String?) {
        self.init(items: items, nextHref: nextHref, collectionTitle: nil)
    }

    public init(arrayLiteral elements: MusicItemType...) {
        self.init(items: elements, nextHref: nil, collectionTitle: nil)
    }

    public init<S: Sequence>(_ elements: S) where MusicItemType == S.Element {
        self.init(items: Array(elements), nextHref: nil, collectionTitle: nil)
    }

    public var title: String? { collectionTitle }

    public var hasNextBatch: Bool { nextHref != nil }

    public var startIndex: Index { items.startIndex }
    public var endIndex: Index { items.endIndex }

    public func index(after i: Index) -> Index { items.index(after: i) }
    public func index(before i: Index) -> Index { items.index(before: i) }

    public func formIndex(after i: inout Index) { items.formIndex(after: &i) }
    public func formIndex(before i: inout Index) { items.formIndex(before: &i) }

    public func index(_ i: Index, offsetBy distance: Int) -> Index { items.index(i, offsetBy: distance) }

    public func index(_ i: Index, offsetBy distance: Int, limitedBy limit: Index) -> Index? {
        items.index(i, offsetBy: distance, limitedBy: limit)
    }

    public func distance(from start: Index, to end: Index) -> Int { items.distance(from: start, to: end) }

    public var indices: Indices { items.indices }

    public subscript(position: Index) -> Element { items[position] }
    public subscript(bounds: Range<Index>) -> SubSequence { items[bounds] }

    public static func += (collection: inout MusicItemCollection<MusicItemType>, nextBatchCollection: MusicItemCollection<MusicItemType>) {
        collection = MusicItemCollection(items: collection.items + nextBatchCollection.items,
                                         nextHref: nextBatchCollection.nextHref,
                                         collectionTitle: collection.collectionTitle)
    }

    public var description: String { "MusicItemCollection(\(items.count) items)" }
    public var debugDescription: String { "MusicItemCollection<\(MusicItemType.self)>(\(items.count) items, hasNextBatch: \(hasNextBatch))" }
}

extension MusicItemCollection: Equatable where MusicItemType: Equatable {
    public static func == (left: MusicItemCollection<MusicItemType>, right: MusicItemCollection<MusicItemType>) -> Bool {
        left.items == right.items && left.nextHref == right.nextHref && left.collectionTitle == right.collectionTitle
    }
}

extension MusicItemCollection: Hashable where MusicItemType: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(items)
        hasher.combine(nextHref)
        hasher.combine(collectionTitle)
    }
}

extension MusicItemCollection where MusicItemType: Decodable {

    public func nextBatch(limit: Int? = nil) async throws -> MusicItemCollection<MusicItemType>? {
        guard let href = nextHref else { return nil }
        let query = limit.map { [URLQueryItem(name: "limit", value: String($0))] } ?? []
        let data = try await RevenantMusicTransport.fetch(path: href, query: query)
        return try JSONDecoder().decode(MusicItemCollection<MusicItemType>.self, from: data)
    }
}

private enum MusicItemCollectionKeys: String, CodingKey {
    case data, next, title
}

extension MusicItemCollection: Decodable where MusicItemType: Decodable {

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: MusicItemCollectionKeys.self)
        items = try container.decodeIfPresent([MusicItemType].self, forKey: .data) ?? []
        nextHref = try container.decodeIfPresent(String.self, forKey: .next)
        collectionTitle = try container.decodeIfPresent(String.self, forKey: .title)
    }
}

extension MusicItemCollection: Encodable where MusicItemType: Encodable {

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: MusicItemCollectionKeys.self)
        try container.encode(items, forKey: .data)
        try container.encodeIfPresent(nextHref, forKey: .next)
        try container.encodeIfPresent(collectionTitle, forKey: .title)
    }
}
