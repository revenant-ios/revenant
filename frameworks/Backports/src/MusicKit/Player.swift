import Foundation
import MediaPlayer

public class MusicPlayer {

    let controller: MPMusicPlayerController

    init(controller: MPMusicPlayerController) {
        self.controller = controller
    }

    func queuedEntries() -> [Queue.Entry] {
        []
    }

    public var isPreparedToPlay: Bool {
        controller.playbackState != .stopped
    }

    public func prepareToPlay() async throws {
        if !queuedEntries().isEmpty {
            throw MusicTokenRequestError.userNotSignedIn
        }
    }

    public func play() async throws {
        try await prepareToPlay()
        controller.play()
    }

    public func pause() {
        controller.pause()
    }

    public func stop() {
        controller.stop()
    }

    public var playbackTime: TimeInterval {
        get { controller.currentPlaybackTime }
        set { controller.currentPlaybackTime = newValue }
    }

    public func beginSeekingForward() {
        controller.beginSeekingForward()
    }

    public func beginSeekingBackward() {
        controller.beginSeekingBackward()
    }

    public func endSeeking() {
        controller.endSeeking()
    }

    public func skipToNextEntry() async throws {
        controller.skipToNextItem()
    }

    public func restartCurrentEntry() {
        controller.skipToBeginning()
    }

    public func skipToPreviousEntry() async throws {
        controller.skipToPreviousItem()
    }
}

extension MusicPlayer {

    public class Queue: ExpressibleByArrayLiteral {

        public typealias ArrayLiteralElement = any PlayableMusicItem

        var storedEntries: [Entry]

        init(storedEntries: [Entry] = []) {
            self.storedEntries = storedEntries
        }

        public required convenience init(arrayLiteral elements: (any PlayableMusicItem)...) {
            self.init(storedEntries: elements.map { Entry(item: $0) })
        }

        public required convenience init<S>(_ entries: S, startingAt startEntry: S.Element? = nil) where S: Sequence, S.Element == Entry {
            self.init(storedEntries: Array(entries))
        }

        public required convenience init<S, PlayableMusicItemType>(for playableItems: S, startingAt startPlayableItem: S.Element? = nil) where S: Sequence, PlayableMusicItemType: PlayableMusicItem, PlayableMusicItemType == S.Element {
            self.init(storedEntries: playableItems.map { Entry(item: $0) })
        }

        public var entries: Entries {
            get { Entries(storedEntries) }
            set { storedEntries = Array(newValue) }
        }

        public var currentEntry: Entry? {
            nil
        }

        public func insert<PlayableMusicItemType>(_ playableItem: PlayableMusicItemType, position: EntryInsertionPosition) async throws where PlayableMusicItemType: PlayableMusicItem {
            insertEntries([Entry(item: playableItem)], position: position)
        }

        public func insert<S, PlayableMusicItemType>(_ playableItems: S, position: EntryInsertionPosition) async throws where S: Sequence, PlayableMusicItemType: PlayableMusicItem, PlayableMusicItemType == S.Element {
            insertEntries(playableItems.map { Entry(item: $0) }, position: position)
        }

        public func insert<S>(_ entries: S, position: EntryInsertionPosition) async throws where S: Sequence, S.Element == Entry {
            insertEntries(Array(entries), position: position)
        }

        public func insert(_ entry: Entry, position: EntryInsertionPosition) async throws {
            insertEntries([entry], position: position)
        }

        private func insertEntries(_ new: [Entry], position: EntryInsertionPosition) {
            switch position {
            case .tail: storedEntries.append(contentsOf: new)
            case .afterCurrentEntry: storedEntries.append(contentsOf: new)
            }
        }

        public enum EntryInsertionPosition: Sendable {
            case afterCurrentEntry
            case tail
        }

        public struct Entries: Equatable, Hashable, RandomAccessCollection, ExpressibleByArrayLiteral {

            private var elements: [Entry]

            init(_ elements: [Entry]) {
                self.elements = elements
            }

            public init(arrayLiteral elements: Entry...) {
                self.elements = elements
            }

            public typealias Element = Entry
            public typealias Index = Int
            public typealias SubSequence = ArraySlice<Entry>
            public typealias Indices = Range<Int>
            public typealias ArrayLiteralElement = Entry

            public var startIndex: Int { elements.startIndex }
            public var endIndex: Int { elements.endIndex }
            public func index(after i: Int) -> Int { elements.index(after: i) }
            public func index(before i: Int) -> Int { elements.index(before: i) }
            public subscript(position: Int) -> Entry { elements[position] }
            public subscript(bounds: Range<Int>) -> ArraySlice<Entry> { elements[bounds] }
        }

        public struct Entry: Equatable, Hashable, Identifiable, CustomStringConvertible {

            public let id: String
            public let title: String
            public let subtitle: String?
            public let artwork: Artwork?
            public let item: Item?
            public let transientItem: (any PlayableMusicItem)?
            public let isTransient: Bool

            init(item: any PlayableMusicItem) {
                self.id = UUID().uuidString
                self.item = Entry.catalogueItem(item)
                self.transientItem = nil
                self.isTransient = false
                if let song = item as? Song {
                    self.title = song.title
                    self.subtitle = song.artistName
                    self.artwork = song.artwork
                } else if let video = item as? MusicVideo {
                    self.title = video.title
                    self.subtitle = video.artistName
                    self.artwork = video.artwork
                } else {
                    self.title = ""
                    self.subtitle = nil
                    self.artwork = nil
                }
            }

            private static func catalogueItem(_ item: any PlayableMusicItem) -> Item? {
                if let song = item as? Song { return .song(song) }
                if let video = item as? MusicVideo { return .musicVideo(video) }
                return nil
            }

            public static func == (left: Entry, right: Entry) -> Bool {
                left.id == right.id
            }

            public func hash(into hasher: inout Hasher) {
                hasher.combine(id)
            }

            public var description: String {
                "Entry(id: \(id), title: \(title))"
            }

            public enum Item: MusicItem, Equatable, Hashable, Identifiable, Sendable, PlayableMusicItem {
                case song(Song)
                case musicVideo(MusicVideo)

                public var id: MusicItemID {
                    switch self {
                    case .song(let song): return song.id
                    case .musicVideo(let video): return video.id
                    }
                }

                public var playParameters: PlayParameters? {
                    switch self {
                    case .song(let song): return song.playParameters
                    case .musicVideo(let video): return video.playParameters
                    }
                }
            }
        }
    }
}

public class ApplicationMusicPlayer: MusicPlayer {

    public static let shared = ApplicationMusicPlayer()

    private var applicationQueue = ApplicationMusicPlayer.Queue()

    private init() {
        super.init(controller: MPMusicPlayerController.applicationMusicPlayer)
    }

    override func queuedEntries() -> [MusicPlayer.Queue.Entry] {
        applicationQueue.storedEntries
    }

    public var queue: ApplicationMusicPlayer.Queue {
        get { applicationQueue }
        set { applicationQueue = newValue }
    }

    public class Queue: MusicPlayer.Queue {
    }
}

public class SystemMusicPlayer: MusicPlayer {

    public static let shared = SystemMusicPlayer()

    private var systemQueue = MusicPlayer.Queue()

    private init() {
        super.init(controller: MPMusicPlayerController.iPodMusicPlayer)
    }

    override func queuedEntries() -> [MusicPlayer.Queue.Entry] {
        systemQueue.storedEntries
    }

    public var queue: MusicPlayer.Queue {
        get { systemQueue }
        set { systemQueue = newValue }
    }
}
