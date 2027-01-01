import Foundation
import Combine
import MediaPlayer

extension MusicPlayer.PlaybackStatus {
    public static func == (a: MusicPlayer.PlaybackStatus, b: MusicPlayer.PlaybackStatus) -> Bool { String(describing: a) == String(describing: b) }
}

extension MusicPlayer.RepeatMode {
    public static func == (a: MusicPlayer.RepeatMode, b: MusicPlayer.RepeatMode) -> Bool { String(describing: a) == String(describing: b) }
}

extension MusicPlayer.ShuffleMode {
    public static func == (a: MusicPlayer.ShuffleMode, b: MusicPlayer.ShuffleMode) -> Bool { String(describing: a) == String(describing: b) }
}

extension MusicPlayer.Queue.EntryInsertionPosition {
    public static func == (a: MusicPlayer.Queue.EntryInsertionPosition, b: MusicPlayer.Queue.EntryInsertionPosition) -> Bool {
        String(describing: a) == String(describing: b)
    }
}

extension MusicPlayer.Queue: Hashable {
    public static func == (left: MusicPlayer.Queue, right: MusicPlayer.Queue) -> Bool { left === right }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(self))
    }
}

extension MusicPlayer.Queue.Entry.Item {
    public static func == (a: MusicPlayer.Queue.Entry.Item, b: MusicPlayer.Queue.Entry.Item) -> Bool {
        switch (a, b) {
        case let (.song(x), .song(y)): return x == y
        case let (.musicVideo(x), .musicVideo(y)): return x == y
        default: return false
        }
    }
    public var description: String { "Item(id: \(id.rawValue))" }
    public var debugDescription: String { description }
}

extension MusicPlayer.Transition {
    public static func == (a: MusicPlayer.Transition, b: MusicPlayer.Transition) -> Bool {
        switch (a, b) {
        case (.none, .none): return true
        case let (.crossfade(x), .crossfade(y)): return x == y
        default: return false
        }
    }
    public var description: String {
        switch self {
        case .none: return ".none"
        case .crossfade(let options): return ".crossfade(\(options.duration.map { "\($0)" } ?? "nil"))"
        }
    }
    public var debugDescription: String { description }
}

extension MusicPlayer.Transition.CrossfadeOptions {
    public static func == (a: MusicPlayer.Transition.CrossfadeOptions, b: MusicPlayer.Transition.CrossfadeOptions) -> Bool {
        a.duration == b.duration
    }
    public var description: String { "CrossfadeOptions(duration: \(duration.map { "\($0)" } ?? "nil"))" }
    public var debugDescription: String { description }
}

extension MusicPlayer.Transition.CrossfadeOptions: CustomStringConvertible, CustomDebugStringConvertible {}

extension MusicPlayer.Queue.Entry.Item: CustomStringConvertible, CustomDebugStringConvertible, MusicPropertyContainer {}

extension MusicPlayer.Transition: CustomStringConvertible, CustomDebugStringConvertible {}
