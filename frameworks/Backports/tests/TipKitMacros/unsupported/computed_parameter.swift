import TipKit

struct Computed: Tip {
    @Parameter
    static var count: Int { 1 }

    var title: Text { Text("x") }
}
