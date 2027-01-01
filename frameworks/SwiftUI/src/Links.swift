import UIKit

final class NodeLink {
    fileprivate(set) unowned(unsafe) var node: Node?
    init(_ node: Node) { self.node = node }
    var composite: CompositeNode? { node as? CompositeNode }
    func sever() { node = nil }
}

final class ControllerLink {
    private(set) weak var controller: UIViewController?
    init(_ controller: UIViewController) { self.controller = controller }
}
