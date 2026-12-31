import TipKit

struct Ruled: Tip {
    @Parameter
    static var count: Int = 0

    var title: Text { Text("x") }
    var rules: [Rule] {
        #Rule(Self.$count) { $0 > 3 }
    }
}
