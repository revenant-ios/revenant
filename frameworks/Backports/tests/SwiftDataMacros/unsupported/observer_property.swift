import SwiftData

@Model
final class Observed {
    var value: Int = 0 { didSet { print(value) } }
}
