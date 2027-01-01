import TipKit

struct Untyped: Tip {
    @Parameter
    static var count = 0

    var title: Text { Text("x") }
}
