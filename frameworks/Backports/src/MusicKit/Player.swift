import Foundation
import Combine
import MediaPlayer
import Observation

public class MusicPlayer {

    let controller: MPMusicPlayerController
    public let state: MusicPlayer.State

    init(controller: MPMusicPlayerController) {
        self.controller = controller
        self.state = State(controller: controller)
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

    @Observable
    public class Queue: ExpressibleByArrayLiteral, ObservableObject {

        public typealias ArrayLiteralElement = any PlayableMusicItem

        var storedEntries: [Entry] {
            willSet { changes.send() }
        }

        private let changes = PassthroughSubject<Void, Never>()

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

        public typealias ObjectWillChangePublisher = AnyPublisher<Void, Never>

        public var objectWillChange: AnyPublisher<Void, Never> {
            changes.eraseToAnyPublisher()
        }

        private var currentStorage: Entry?

        public var currentEntry: Entry? {
            get { currentStorage }
            set { currentStorage = newValue }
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
            public let startTime: TimeInterval?
            public let endTime: TimeInterval?

            public init(_ playableMusicItem: any PlayableMusicItem, startTime: TimeInterval? = nil, endTime: TimeInterval? = nil) {
                self.init(item: playableMusicItem, startTime: startTime, endTime: endTime)
            }

            init(item: any PlayableMusicItem, startTime: TimeInterval? = nil, endTime: TimeInterval? = nil) {
                self.id = UUID().uuidString
                self.item = Entry.catalogueItem(item)
                self.transientItem = nil
                self.isTransient = false
                self.startTime = startTime
                self.endTime = endTime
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

            public enum Item: MusicItem, Equatable, Hashable, Identifiable, Sendable, PlayableMusicItem, Codable {
                case song(Song)
                case musicVideo(MusicVideo)

                private enum TypeKey: String, CodingKey {
                    case type
                }

                public init(from decoder: any Decoder) throws {
                    let type = try decoder.container(keyedBy: TypeKey.self).decode(String.self, forKey: .type)
                    switch type {
                    case "songs": self = .song(try Song(from: decoder))
                    case "music-videos": self = .musicVideo(try MusicVideo(from: decoder))
                    default:
                        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Entry.Item cannot be decoded from type \(type)"))
                    }
                }

                public func encode(to encoder: any Encoder) throws {
                    switch self {
                    case .song(let song): try song.encode(to: encoder)
                    case .musicVideo(let video): try video.encode(to: encoder)
                    }
                }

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

@_inheritsConvenienceInitializers public class ApplicationMusicPlayer: MusicPlayer {

    public static let shared = ApplicationMusicPlayer()

    private var applicationQueue = ApplicationMusicPlayer.Queue()

    public var transition: MusicPlayer.Transition = .none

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

        public required convenience init(arrayLiteral elements: (any PlayableMusicItem)...) {
            self.init(storedEntries: elements.map { MusicPlayer.Queue.Entry(item: $0) })
        }

        public required convenience init<S>(_ entries: S, startingAt startEntry: S.Element? = nil) where S: Sequence, S.Element == MusicPlayer.Queue.Entry {
            self.init(storedEntries: Array(entries))
        }

        public required convenience init<S, PlayableMusicItemType>(for playableItems: S, startingAt startPlayableItem: S.Element? = nil) where S: Sequence, PlayableMusicItemType: PlayableMusicItem, PlayableMusicItemType == S.Element {
            self.init(storedEntries: playableItems.map { MusicPlayer.Queue.Entry(item: $0) })
        }
    }
}

@_inheritsConvenienceInitializers public class SystemMusicPlayer: MusicPlayer {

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

extension MusicPlayer {

    public class State: ObservableObject, Observable {

        public typealias ObjectWillChangePublisher = AnyPublisher<Void, Never>

        private let changes = PassthroughSubject<Void, Never>()
        private let registrar = ObservationRegistrar()
        private let controller: MPMusicPlayerController
        private var observer: NSObjectProtocol?

        init(controller: MPMusicPlayerController) {
            self.controller = controller
            controller.beginGeneratingPlaybackNotifications()
            observer = NotificationCenter.default.addObserver(forName: NSNotification.Name.MPMusicPlayerControllerPlaybackStateDidChange,
                                                              object: controller, queue: nil) { [weak self] _ in
                self?.notifyChange()
            }
        }

        private func notifyChange() {
            changes.send()
            registrar.withMutation(of: self, keyPath: \.playbackStatus) {}
            registrar.withMutation(of: self, keyPath: \.playbackRate) {}
            registrar.withMutation(of: self, keyPath: \.repeatMode) {}
            registrar.withMutation(of: self, keyPath: \.shuffleMode) {}
        }

        deinit {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
            controller.endGeneratingPlaybackNotifications()
        }

        public var objectWillChange: AnyPublisher<Void, Never> {
            changes.eraseToAnyPublisher()
        }

        public var playbackStatus: PlaybackStatus {
            registrar.access(self, keyPath: \.playbackStatus)
            return PlaybackStatus(controller.playbackState)
        }

        public var playbackRate: Float {
            registrar.access(self, keyPath: \.playbackRate)
            return controller.playbackState == .playing ? 1 : 0
        }

        public var repeatMode: RepeatMode? {
            get {
                registrar.access(self, keyPath: \.repeatMode)
                return RepeatMode(controller.repeatMode)
            }
            set {
                switch newValue {
                case .some(.none): controller.repeatMode = .none
                case .some(.one): controller.repeatMode = .one
                case .some(.all): controller.repeatMode = .all
                case .none: controller.repeatMode = .default
                }
            }
        }

        public var shuffleMode: ShuffleMode? {
            get {
                registrar.access(self, keyPath: \.shuffleMode)
                return ShuffleMode(controller.shuffleMode)
            }
            set {
                switch newValue {
                case .some(.off): controller.shuffleMode = .off
                case .some(.songs): controller.shuffleMode = .songs
                case .none: controller.shuffleMode = .default
                }
            }
        }

        public var audioVariant: AudioVariant? {
            nil
        }
    }

    public enum PlaybackStatus: Equatable, Hashable, Sendable {
        case stopped
        case playing
        case paused
        case interrupted
        case seekingForward
        case seekingBackward

        init(_ state: MPMusicPlaybackState) {
            switch state {
            case .playing: self = .playing
            case .paused: self = .paused
            case .interrupted: self = .interrupted
            case .seekingForward: self = .seekingForward
            case .seekingBackward: self = .seekingBackward
            default: self = .stopped
            }
        }
    }

    public enum RepeatMode: Sendable {
        case none
        case one
        case all

        init?(_ mode: MPMusicRepeatMode) {
            switch mode {
            case .none: self = .none
            case .one: self = .one
            case .all: self = .all
            default: return nil
            }
        }
    }

    public enum ShuffleMode: Sendable {
        case off
        case songs

        init?(_ mode: MPMusicShuffleMode) {
            switch mode {
            case .off: self = .off
            case .songs: self = .songs
            default: return nil
            }
        }
    }

    public enum Transition: Equatable, Hashable, Sendable {
        case none
        case crossfade(options: CrossfadeOptions)

        public static var crossfade: Transition {
            .crossfade(options: CrossfadeOptions())
        }

        public static func crossfade(duration: TimeInterval?) -> Transition {
            .crossfade(options: CrossfadeOptions(duration: duration))
        }

        public struct CrossfadeOptions: Equatable, Hashable, Sendable {
            let duration: TimeInterval?

            public init(duration: TimeInterval? = nil) {
                self.duration = duration
            }
        }
    }
}
