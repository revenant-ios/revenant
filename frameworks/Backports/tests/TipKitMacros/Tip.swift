import TipKit

struct ProductTip: Tip {
    @Parameter
    static var viewCount: Int = 0

    @Parameter(.transient)
    static var isFavorite: Bool = false

    @Parameter
    var localCount: Int = 2

    var title: Text { Text("Share") }
}
