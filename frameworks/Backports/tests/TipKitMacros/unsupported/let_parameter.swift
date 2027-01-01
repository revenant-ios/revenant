import TipKit

struct Constant: Tip {
    @Parameter
    static let count: Int = 0

    var title: Text { Text("x") }
}
