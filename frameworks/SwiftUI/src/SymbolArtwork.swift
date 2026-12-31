import UIKit

enum SymbolArtwork {
    private static let buttons = [
        "plus": "UIButtonBarNew", "xmark": "UIButtonBarStop", "multiply": "UIButtonBarStop", "trash": "UIButtonBarTrash",
        "square.and.pencil": "UIButtonBarCompose", "square.and.arrow.up": "UIButtonBarAction", "magnifyingglass": "UIButtonBarSearch",
        "arrow.clockwise": "UIButtonBarRefresh", "bookmark": "UIButtonBarBookmarks", "book": "UIButtonBarBookmarks",
        "folder": "UIButtonBarOrganize", "arrowshape.turn.up.left": "UIButtonBarReply", "camera": "UIButtonBarCamera",
        "play": "UIButtonBarPlay", "pause": "UIButtonBarPause", "forward.end": "UIButtonBarFastForward",
        "backward.end": "UIButtonBarRewind", "chevron.left": "UIButtonBarArrowLeft", "chevron.right": "UIButtonBarArrowRight",
        "chevron.up": "UIButtonBarArrowUp", "chevron.down": "UIButtonBarArrowDown", "arrow.left": "UIButtonBarPreviousSlide",
        "arrow.right": "UIButtonBarNextSlide", "location": "UIButtonBarLocate", "scope": "UIButtonBarLocate", "info.circle": "UIButtonBarInfo",
    ]
    private static let tabs = [
        "star": "UITabBarFavoritesTemplate", "person": "UITabBarContactsTemplate", "person.crop.circle": "UITabBarContactsTemplate",
        "person.2": "UITabBarMostViewedTemplate", "person.3": "UITabBarMostViewedTemplate", "clock": "UITabBarHistoryTemplate",
        "magnifyingglass": "UITabBarSearchTemplate", "ellipsis": "UITabBarMoreTemplate", "bookmark": "UITabBarBookmarksTemplate",
        "book": "UITabBarBookmarksTemplate", "arrow.down.circle": "UITabBarDownloadsTemplate",
    ]
    private static let content = [
        "plus": "UIButtonBarNew", "xmark": "UIButtonBarStop", "multiply": "UIButtonBarStop", "trash": "UIButtonBarTrash",
        "trash.fill": "UIButtonBarTrash", "square.and.pencil": "UIButtonBarCompose", "square.and.arrow.up": "UIButtonBarAction",
        "magnifyingglass": "UIButtonBarSearch", "arrow.clockwise": "UIButtonBarRefresh", "camera.fill": "UIButtonBarCamera",
        "play.fill": "UIButtonBarPlay", "pause.fill": "UIButtonBarPause", "arrowtriangle.left.fill": "UIButtonBarArrowLeft",
        "arrowtriangle.right.fill": "UIButtonBarArrowRight", "arrowtriangle.up.fill": "UIButtonBarArrowUp",
        "arrowtriangle.down.fill": "UIButtonBarArrowDown", "arrowshape.turn.up.left.fill": "UIButtonBarReply", "book": "UIButtonBarBookmarks",
        "person.fill": "UITabBarContactsTemplate", "person.3.fill": "UITabBarMostViewedTemplate", "eye.fill": "UIActivityQuickLook",
        "printer.fill": "UIActivityPrint",
    ]
    private static let solid: Set<String> = [
        "house", "heart", "star", "person", "bell", "lock", "paperplane", "bubble.left", "bubble.right", "moon", "bolt", "doc",
        "square.grid.2x2", "speaker", "play", "pause", "stop", "forward", "backward", "envelope", "location", "folder", "bookmark",
    ]

    private static func released(_ name: String?) -> UIImage? {
        let selector = NSSelectorFromString("kitImageNamed:")
        guard let name, let source = UIImage.self as AnyObject as? NSObjectProtocol, source.responds(to: selector) else { return nil }
        return source.perform(selector, with: name + ".png")?.takeUnretainedValue() as? UIImage
    }

    private static func base(_ name: String) -> String { name.hasSuffix(".fill") ? String(name.dropLast(5)) : name }

    private static func drawn(_ name: String, _ points: CGFloat, _ color: UIColor) -> UIImage? {
        let outline = base(name)
        let chosen = solid.contains(outline) ? outline + ".fill" : name
        guard SymbolGlyphs.resolve(chosen) != nil else { return nil }
        return SymbolPictures.picture(named: chosen, points: points, bold: true, color: color)
    }

    static func bar(_ name: String) -> UIImage? { released(buttons[base(name)]) ?? drawn(name, 22, .white) }

    static func tab(_ name: String) -> UIImage? { released(tabs[base(name)]) ?? drawn(name, 28, .black) }

    static func inContent(_ name: String, points: CGFloat) -> UIImage? {
        guard let picture = released(content[name]) else { return nil }
        let longest = max(picture.size.width, picture.size.height)
        let side = points * 0.9
        guard longest > 0, side <= longest * 1.3 else { return nil }
        let scale = side / longest
        let size = CGSize(width: picture.size.width * scale, height: picture.size.height * scale)
        UIGraphicsBeginImageContextWithOptions(CGSize(width: points, height: points), false, 0)
        defer { UIGraphicsEndImageContext() }
        picture.draw(in: CGRect(x: (points - size.width) / 2, y: (points - size.height) / 2, width: size.width, height: size.height))
        return UIGraphicsGetImageFromCurrentImageContext()
    }
}
