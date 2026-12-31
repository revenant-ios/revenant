import UIKit

private final class SymbolKey: NSObject {
    let name: String
    let points: CGFloat
    let bold: Bool
    let color: UIColor

    init(name: String, points: CGFloat, bold: Bool, color: UIColor) {
        self.name = name
        self.points = points
        self.bold = bold
        self.color = color
    }

    override var hash: Int {
        var hasher = Hasher()
        hasher.combine(name)
        hasher.combine(points)
        hasher.combine(bold)
        return hasher.finalize()
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? SymbolKey else { return false }
        return name == other.name && points == other.points && bold == other.bold && color.isEqual(other.color)
    }
}

enum SymbolPictures {
    nonisolated(unsafe) private static let drawn = NSCache<SymbolKey, UIImage>()

    nonisolated(unsafe) private static var absentFromBundle: Set<String> = []

    static func bundled(_ name: String) -> UIImage? {
        guard !absentFromBundle.contains(name) else { return nil }
        let found = UIImage(named: name)
        if found == nil { absentFromBundle.insert(name) }
        return found
    }

    static func picture(named name: String, points: CGFloat, bold: Bool, color: UIColor) -> UIImage? {
        let key = SymbolKey(name: name, points: points, bold: bold, color: color)
        if let known = drawn.object(forKey: key) { return known }
        guard let shape = SymbolArtwork.inContent(name, points: points) ?? SymbolGlyphs.image(named: name, points: points, bold: bold) ?? SymbolGlyphs.placeholder(points: points) else { return nil }
        let picture = templated(shape, color)
        drawn.setObject(picture, forKey: key)
        return picture
    }
}
