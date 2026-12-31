import UIKit
import CoreGraphics

enum LazyCell {
    case built(LayoutNode)
    case pending(ForEachNode, Int)
}

class LazyContainerNode: ContainerNode, PreparesRows {
    let axis: Axis
    var cross: Axis { axis == .vertical ? .horizontal : .vertical }
    var spacing: CGFloat = 8
    private var cells: [LazyCell] = []
    private var cellsAreStale = true
    private var lines: [Range<CGFloat>] = []
    private var trackCount = 1
    private var shown: Range<Int> = 0..<0
    private var estimate: CGFloat?
    private var estimateIsSettled = false
    private var anchor: (kid: LayoutNode, position: CGFloat)?
    private var reported: CGFloat = 0

    init(axis: Axis) {
        self.axis = axis
        super.init()
    }

    func tracks(_ proposed: CGFloat?) -> [CGFloat?] { [proposed] }
    func placedSize(_ size: CGSize, in track: CGFloat) -> CGSize { size }
    func crossOffset(_ kid: LayoutNode, _ size: CGSize, in track: CGFloat) -> CGFloat { 0 }
    func crossOffsets(_ kids: [LayoutNode], _ sizes: [CGSize], in track: CGFloat) -> [CGFloat] {
        zip(kids, sizes).map { crossOffset($0, $1, in: track) }
    }

    func adoptContent(_ view: any View, _ env: EnvironmentValues) {
        var inner = env
        inner.buildsElementsOnDemand = true
        content = adopt(reconcile(content, view, inner))
    }

    override func dropSizeCache() {
        super.dropSizeCache()
        cellsAreStale = true
    }

    override func mountContents() {
        content?.mount()
        needsLayout = true
    }

    private func refreshCells() {
        guard cellsAreStale else { return }
        cellsAreStale = false
        cells = []
        anchor = nil
        content?.appendCells(to: &cells)
        var hasBuilt = false
        for case .built(let kid) in cells {
            kid.stackAxis = kidAxis
            hasBuilt = true
        }
        if !hasBuilt {
            estimate = nil
            estimateIsSettled = false
        }
    }

    var kidAxis: Axis? { nil }

    private func build(_ index: Int) {
        guard case .pending(let source, let element) = cells[index] else { return }
        let node = source.element(element)
        node.mount()
        var replacement: [LazyCell] = []
        node.appendCells(to: &replacement)
        for case .built(let kid) in replacement { kid.stackAxis = kidAxis }
        cells.replaceSubrange(index...index, with: replacement)
    }

    private func adoptBuiltElements() {
        for index in cells.indices.reversed() {
            if case .pending(let source, let element) = cells[index], source.isBuilt(element) { build(index) }
        }
    }

    private func proposal(_ track: CGFloat?) -> ProposedSize {
        var proposal = ProposedSize.unspecified
        proposal[cross] = track
        return proposal
    }

    private func sample(_ tracks: [CGFloat?]) {
        guard estimate == nil else { return }
        var index = 0
        while index < cells.count {
            build(index)
            guard index < cells.count else { return }
            if case .built(let kid) = cells[index] {
                estimate = kid.sizeThatFits(proposal(tracks[0]))[axis]
                return
            }
            index += 1
        }
    }

    private func extent(ofLine start: Int, _ tracks: [CGFloat?]) -> CGFloat {
        var extent: CGFloat = 0
        for (offset, track) in tracks.enumerated() where start + offset < cells.count {
            switch cells[start + offset] {
            case .built(let kid): extent = max(extent, kid.sizeThatFits(proposal(track))[axis])
            case .pending: extent = max(extent, estimate ?? 0)
            }
        }
        return extent
    }

    private func isBuilt(_ line: Range<Int>) -> Bool {
        line.allSatisfy { if case .built = cells[$0] { return true } else { return false } }
    }

    private func arrange(_ tracks: [CGFloat?], building window: Range<CGFloat>?) {
        trackCount = tracks.count
        lines = []
        var position: CGFloat = 0
        var start = 0
        while start < cells.count {
            var extent = self.extent(ofLine: start, tracks)
            if let window, position < window.upperBound, position + extent >= window.lowerBound {
                var index = start
                while index < min(start + tracks.count, cells.count) {
                    let before = cells.count
                    if case .pending = cells[index] {
                        build(index)
                        if cells.count < before { continue }
                    }
                    index += 1
                }
                guard start < cells.count else { break }
                extent = self.extent(ofLine: start, tracks)
            }
            lines.append(position..<(position + extent))
            position += extent + spacing
            start += tracks.count
        }
    }

    private func settleEstimate() {
        estimateIsSettled = true
        var measured: CGFloat = 0
        var measuredLines = 0
        for (line, extent) in lines.enumerated() {
            let start = line * trackCount
            guard isBuilt(start..<min(start + trackCount, cells.count)) else { continue }
            measured += extent.upperBound - extent.lowerBound
            measuredLines += 1
        }
        if measuredLines > 0 { estimate = round(measured / CGFloat(measuredLines)) }
    }

    private var total: CGFloat { lines.last?.upperBound ?? 0 }

    override func computeSize(_ proposed: ProposedSize) -> CGSize {
        refreshCells()
        let tracks = self.tracks(proposed[cross])
        guard !tracks.isEmpty, !cells.isEmpty else { return .zero }
        sample(tracks)
        arrange(tracks, building: scroller == nil ? -CGFloat.infinity..<CGFloat.infinity : nil)
        reported = total
        var size = CGSize.zero
        size[axis] = total
        size[cross] = proposed[cross] ?? widest(tracks)
        return size
    }

    private func widest(_ tracks: [CGFloat?]) -> CGFloat {
        var extents = [CGFloat](repeating: 0, count: tracks.count)
        for (index, cell) in cells.enumerated() {
            guard case .built(let kid) = cell else { continue }
            let track = tracks[index % tracks.count]
            extents[index % tracks.count] = max(extents[index % tracks.count], track ?? kid.sizeThatFits(proposal(track))[cross])
        }
        return extents.reduce(0, +) + spacing * CGFloat(tracks.count - 1)
    }

    var scroller: ScrollNode? {
        var current = parent
        while let node = current {
            if let scroll = node as? ScrollNode, scroll.axes.contains(axis == .vertical ? .vertical : .horizontal) { return scroll }
            current = node.parent
        }
        return nil
    }

    private func window(in scroll: ScrollNode?) -> Range<CGFloat> {
        guard let scroll else { return -CGFloat.infinity..<CGFloat.infinity }
        let visible = uiView.convert(scroll.scrollView.bounds, from: scroll.scrollView)
        return axis == .vertical ? visible.minY..<visible.maxY : visible.minX..<visible.maxX
    }

    private func lines(in window: Range<CGFloat>) -> Range<Int> {
        var low = 0, high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if lines[middle].upperBound < window.lowerBound { low = middle + 1 } else { high = middle }
        }
        var end = low
        while end < lines.count, lines[end].lowerBound < window.upperBound { end += 1 }
        return low..<end
    }

    override func layoutContents(_ size: CGSize) {
        refreshCells()
        let scroll = scroller
        scroll?.follow(self)
        show(size, scroll)
    }

    func viewportMoved() {
        guard !cellsAreStale, !needsLayout else { return }
        let scroll = scroller
        let wanted = self.lines(in: window(in: scroll))
        guard wanted != shown else { return }
        show(uiView.bounds.size, scroll)
    }

    private func show(_ size: CGSize, _ scroll: ScrollNode?) {
        let tracks = self.tracks(size[cross])
        guard !tracks.isEmpty else { return }
        sample(tracks)
        arrange(tracks, building: window(in: scroll))
        if !estimateIsSettled {
            settleEstimate()
            arrange(tracks, building: window(in: scroll))
        }
        if let scroll { holdAnchor(tracks, scroll) }
        shown = self.lines(in: window(in: scroll))
        placeShown(tracks.map { $0 ?? size[cross] })
        if scroll != nil { RowPreparation.request(for: self) }
        if abs(total - reported) >= 1 {
            reported = total
            extentMoved(scroll)
        }
    }

    func prepareNextRow() -> Bool {
        guard !cellsAreStale, !needsLayout, let scroll = scroller else { return false }
        let visible = window(in: scroll)
        let ahead = lines(in: visible.lowerBound..<(visible.upperBound + scroll.scrollView.bounds.size[axis]))
        let tracks = self.tracks(uiView.bounds.size[cross])
        for index in (shown.upperBound * trackCount)..<max(shown.upperBound * trackCount, min(ahead.upperBound * trackCount, cells.count)) {
            guard case .pending(let source, let element) = cells[index] else { continue }
            if source.prepare(element, proposal(tracks[index % trackCount] ?? uiView.bounds.size[cross]), along: kidAxis) { return true }
        }
        return false
    }

    private func holdAnchor(_ tracks: [CGFloat?], _ scroll: ScrollNode) {
        guard let held = anchor, window(in: scroll).contains(held.position) else { return }
        var position = held.position
        while let line = line(of: held.kid) {
            let moved = round(lines[line].lowerBound - position)
            guard moved != 0 else { return }
            position += moved
            scroll.shift(by: moved, along: axis)
            arrange(tracks, building: window(in: scroll))
        }
    }

    private func line(of kid: LayoutNode) -> Int? {
        for (index, cell) in cells.enumerated() {
            if case .built(let node) = cell, node === kid { return index / trackCount }
        }
        return nil
    }

    private func placeShown(_ tracks: [CGFloat]) {
        let first = shown.lowerBound * tracks.count
        let last = min(shown.upperBound * tracks.count, cells.count)
        var placed: [(kid: LayoutNode, line: Int, track: Int, size: CGSize)] = []
        for index in first..<max(first, last) {
            guard case .built(let kid) = cells[index] else { continue }
            let track = index % tracks.count
            placed.append((kid, index / tracks.count, track, placedSize(kid.sizeThatFits(proposal(tracks[track])), in: tracks[track])))
        }
        let visible = window(in: scroller)
        anchor = (placed.first { visible.contains(lines[$0.line].lowerBound) } ?? placed.first).map { ($0.kid, lines[$0.line].lowerBound) }
        syncSubviews(uiView, placed.map { $0.kid })
        var starts: [CGFloat] = []
        var running: CGFloat = 0
        for track in tracks {
            starts.append(running)
            running += track + spacing
        }
        for track in tracks.indices {
            let column = placed.filter { $0.track == track }
            let offsets = crossOffsets(column.map { $0.kid }, column.map { $0.size }, in: tracks[track])
            for (entry, offset) in zip(column, offsets) { place(entry.kid, entry.size, lines[entry.line].lowerBound, starts[track] + offset) }
        }
    }

    private func place(_ kid: LayoutNode, _ size: CGSize, _ main: CGFloat, _ crossOffset: CGFloat) {
        let origin = axis == .vertical ? CGPoint(x: crossOffset, y: main) : CGPoint(x: main, y: crossOffset)
        kid.place(CGRect(origin: origin, size: size))
    }

    private func extentMoved(_ scroll: ScrollNode?) {
        guard let scroll else { return }
        var current: Node? = self
        while let node = current, node !== scroll {
            if let layout = node as? LayoutNode { layout.forgetSize() }
            current = node.parent
        }
        scroll.forgetSize()
        scroll.contentExtentMoved()
    }

    func bringIn(_ target: LayoutNode) {
        refreshCells()
        adoptBuiltElements()
        let tracks = self.tracks(uiView.bounds.size[cross])
        guard !tracks.isEmpty else { return }
        for node in sequence(first: target as Node, next: { $0.parent }).prefix(while: { $0 !== self }) {
            guard let kid = node as? LayoutNode, let index = cells.firstIndex(where: { if case .built(let built) = $0 { return built === kid } else { return false } }) else { continue }
            arrange(tracks, building: nil)
            let track = index % tracks.count
            let width = tracks[track] ?? uiView.bounds.size[cross]
            let size = placedSize(kid.sizeThatFits(proposal(width)), in: width)
            if kid.uiView.superview !== uiView { uiView.addSubview(kid.uiView) }
            place(kid, size, lines[index / tracks.count].lowerBound, 0)
            return
        }
    }
}

final class LazyStackNode: LazyContainerNode {
    var alignment = 0
    var guide: StackGuide?

    override var kidAxis: Axis? { axis }

    override func update(_ view: any View, _ env: EnvironmentValues) {
        super.update(view, env)
        guard let stack = view as? VStackLike else { return }
        spacing = stack.stackSpacing ?? 8
        alignment = stack.stackAlignment
        guide = stack.stackGuide
        adoptContent(stack.stackContent, env)
    }

    override func crossOffsets(_ kids: [LayoutNode], _ sizes: [CGSize], in track: CGFloat) -> [CGFloat] {
        if let guide, guide.custom || hasGuides(kids, upTo: self) {
            let aligned = alignedOffsets(kids, sizes, guide, cross, upTo: self)
            let start = offset(track - aligned.extent)
            return aligned.offsets.map { start + $0 }
        }
        return sizes.map { offset(track - $0[cross]) }
    }

    private func offset(_ free: CGFloat) -> CGFloat { alignment < 0 ? 0 : alignment > 0 ? free : free / 2 }
}

func placeInLazyContainers(_ target: LayoutNode) {
    var containers: [LazyContainerNode] = []
    var current = target.parent
    while let node = current, !(node is ScrollNode) {
        if let container = node as? LazyContainerNode { containers.append(container) }
        current = node.parent
    }
    for container in containers.reversed() { container.bringIn(target) }
}
