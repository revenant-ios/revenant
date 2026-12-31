@_spi(Probe) import SwiftUI
import UIKit

final class PerfModel: ObservableObject {
    @Published var tick = 0
}

struct PerfNest: View {
    let depth: Int
    let tick: Int
    let text: Bool
    var body: some View {
        if depth == 0 {
            if text { Text("leaf \(tick % 10)") } else { Color.red.frame(width: CGFloat(10 + tick % 10), height: 8) }
        } else {
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    Color.blue.frame(width: 6, height: 6)
                    PerfNest(depth: depth - 1, tick: tick, text: text)
                    Color.green.frame(width: 6)
                }
                if text { Text("level \(depth)").font(.caption) } else { Color.gray.frame(height: 2) }
            }
            .padding(1)
        }
    }
}

struct PerfScreen: View {
    @ObservedObject var model: PerfModel
    let depth: Int
    let text: Bool
    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<6) { row in PerfNest(depth: depth, tick: model.tick + row, text: text) }
        }
    }
}

func runPerf() {
    for text in [false, true] {
        for depth in 1...5 {
            let model = PerfModel()
            let buildStart = Date()
            let probe = _Probe(PerfScreen(model: model, depth: depth, text: text), width: 320, height: 460)
            let build = Date().timeIntervalSince(buildStart)
            let loops = 20
            let before = _Probe.measurements
            var worst = 0.0
            let start = Date()
            for i in 0..<loops {
                let t0 = Date()
                model.tick = i + 1
                probe.flush()
                worst = max(worst, Date().timeIntervalSince(t0))
            }
            let total = Date().timeIntervalSince(start)
            let after = _Probe.measurements
            logProbe(String(format: "perf %@ depth %d: build+layout %.1f ms, update %.2f ms average, %.2f ms worst, %d sizes computed and %d cached per update",
                            text ? "text" : "color", depth, build * 1000, total / Double(loops) * 1000, worst * 1000,
                            (after.computed - before.computed) / loops, (after.cached - before.cached) / loops))
        }
    }
    let posts = (1...200).map { Post(id: $0, author: ["Ann", "Bob", "Cy"][$0 % 3], text: "Post number \($0): the quick brown fox jumps over the lazy dog, again and again until it wraps.", likes: $0 * 3, comments: ["Nice!", "Agreed"]) }
    let scrolled: [(name: String, view: AnyView)] = [
        ("lazy stack", AnyView(ScrollView { LazyVStack(alignment: .leading) { ForEach(posts) { PostRow(post: .constant($0)) } } })),
        ("list", AnyView(List { ForEach(posts) { PostRow(post: .constant($0)) } }.listStyle(.plain)))
    ]
    measureScrolling(scrolled[...]) {
        logProbe("perf done")
        if perfFromBundle {
            exit(0)
        }
    }
}

func measureScrolling(_ scenarios: ArraySlice<(name: String, view: AnyView)>, finished: @escaping () -> Void) {
    guard let scenario = scenarios.first else {
        finished()
        return
    }
    ScrollMeter(scenario.name, scenario.view).start { measureScrolling(scenarios.dropFirst(), finished: finished) }
}

final class ScrollMeter: NSObject {
    private let name: String
    private let probe: _Probe
    private var scrolled: UIScrollView?
    private var finished: () -> Void = {}
    private var missed = 0
    private var work: [Double] = []
    private let frames = 300
    private let step: CGFloat = 12
    private let opened: Double

    init(_ name: String, _ view: AnyView) {
        self.name = name
        let size = UIScreen.main.applicationFrame.size
        let begun = CACurrentMediaTime()
        probe = _Probe(view, width: size.width, height: size.height)
        opened = CACurrentMediaTime() - begun
    }

    func start(_ finished: @escaping () -> Void) {
        self.finished = finished
        let root = UIViewController()
        UIApplication.shared.keyWindow?.rootViewController = root
        root.view.addSubview(probe.hostView)
        scrolled = first(in: probe.hostView)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            CADisplayLink(target: self, selector: #selector(self.advance(_:))).add(to: .main, forMode: .common)
        }
    }

    private func first(in view: UIView) -> UIScrollView? {
        if let found = view as? UIScrollView { return found }
        for child in view.subviews {
            if let found = first(in: child) { return found }
        }
        return nil
    }

    @objc private func advance(_ link: CADisplayLink) {
        guard let scrolled else {
            link.invalidate()
            logProbe("perf scroll \(name): no scroll view")
            finished()
            return
        }
        let begun = CACurrentMediaTime()
        scrolled.contentOffset.y += step
        scrolled.layoutIfNeeded()
        CATransaction.flush()
        let ended = CACurrentMediaTime()
        work.append(ended - begun)
        if ended - link.timestamp > link.duration { missed += 1 }
        if work.count == frames {
            link.invalidate()
            report(scrolled)
        }
    }

    private func report(_ scrolled: UIScrollView) {
        let ordered = work.sorted()
        logProbe(String(format: "perf scroll %@: opened in %.0f ms, %d of %d frames late, main thread %.1f ms median, %.1f ms 95th percentile, %.1f ms worst, %.0f points travelled of %.0f",
                        name, opened * 1000, missed, frames, ordered[ordered.count / 2] * 1000,
                        ordered[ordered.count * 95 / 100] * 1000, ordered[ordered.count - 1] * 1000,
                        Double(scrolled.contentOffset.y), Double(scrolled.contentSize.height)))
        finished()
    }
}
