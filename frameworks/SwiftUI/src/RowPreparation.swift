import UIKit

protocol PreparesRows: Node {
    func prepareNextRow() -> Bool
}

enum RowPreparation {
    nonisolated(unsafe) private static var waiting: [NodeLink] = []
    nonisolated(unsafe) private static var observer: CFRunLoopObserver?

    static func request(for container: PreparesRows) {
        waiting.removeAll { $0 === container.link }
        waiting.append(container.link)
        guard observer == nil else { return }
        let made = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 0) { _, _ in step() }
        CFRunLoopAddObserver(CFRunLoopGetMain(), made, .commonModes)
        observer = made
    }

    private static func step() {
        while let link = waiting.last {
            if let container = link.node as? PreparesRows, !container.disposed, container.prepareNextRow() {
                CFRunLoopWakeUp(CFRunLoopGetMain())
                return
            }
            waiting.removeAll { $0 === link }
        }
        if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
        observer = nil
    }
}

extension ForEachNode {
    func prepare(_ index: Int, _ proposal: ProposedSize, along axis: Axis?) -> Bool {
        guard isBuilt(index) else {
            _ = element(index)
            return true
        }
        let node = element(index)
        for kid in node.flattened {
            kid.stackAxis = axis
            if !kid.knowsSize(for: proposal) {
                _ = kid.sizeThatFits(proposal)
                return true
            }
        }
        guard node.needsMount else { return false }
        node.mount()
        return true
    }
}
