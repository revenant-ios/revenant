import SwiftUI

struct CalculatorKey: View {
    enum Kind { case digit, operation, equals, clear }
    let title: String
    var kind = Kind.digit
    let action: () -> Void

    private var shades: (Color, Color) {
        switch kind {
        case .digit: return (Color(white: 0.36), Color(white: 0.10))
        case .operation: return (Color(red: 0.62, green: 0.56, blue: 0.50), Color(red: 0.36, green: 0.30, blue: 0.26))
        case .equals: return (Color(red: 1.0, green: 0.62, blue: 0.24), Color(red: 0.86, green: 0.36, blue: 0.02))
        case .clear: return (Color(red: 0.72, green: 0.30, blue: 0.26), Color(red: 0.46, green: 0.10, blue: 0.08))
        }
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: -1)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Glossy(shape: RoundedRectangle(cornerRadius: 9), top: shades.0, bottom: shades.1, edge: .black))
        }
    }
}

struct CalculatorView: View {
    @State private var display = "0"
    @State private var stored: Double?
    @State private var pending: String?
    private let rows = [["7", "8", "9", "÷"], ["4", "5", "6", "×"], ["1", "2", "3", "−"], ["0", ".", "=", "+"]]

    var body: some View {
        VStack(spacing: 9) {
            Text(display)
                .font(.system(size: 48))
                .foregroundColor(Color(red: 0.12, green: 0.16, blue: 0.14))
                .shadow(color: .white.opacity(0.5), radius: 0, x: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, minHeight: 66, alignment: .trailing)
                .padding(.horizontal, 12)
                .background(Glossy(shape: RoundedRectangle(cornerRadius: 8), top: Color(red: 0.80, green: 0.86, blue: 0.80),
                                   bottom: Color(red: 0.62, green: 0.70, blue: 0.63), edge: .black))
            Spacer()
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 9) {
                    ForEach(row, id: \.self) { key in
                        CalculatorKey(title: key, kind: key == "=" ? .equals : "÷×−+".contains(key) ? .operation : .digit) { press(key) }
                    }
                }
            }
            CalculatorKey(title: "C", kind: .clear) { display = "0"; stored = nil; pending = nil }
        }
        .padding(12)
        .background(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.06)], startPoint: .top, endPoint: .bottom))
    }

    private func press(_ key: String) {
        switch key {
        case "0"..."9", ".": display = display == "0" ? key : display + key
        case "=": if let stored, let pending, let value = Double(display) { display = String(apply(pending, stored, value)); self.stored = nil }
        default: stored = Double(display); pending = key; display = "0"
        }
    }

    private func apply(_ op: String, _ a: Double, _ b: Double) -> Double {
        switch op { case "+": return a + b; case "−": return a - b; case "×": return a * b; default: return b == 0 ? 0 : a / b }
    }
}

struct TimerView: View {
    @State private var seconds = 0
    @State private var running = false
    @State private var laps: [Int] = []
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 20) {
            Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                .font(.system(size: 64, design: .monospaced))
            HStack(spacing: 30) {
                Button(running ? "Pause" : "Start") { running.toggle() }
                    .buttonStyle(.borderedProminent)
                Button("Lap") { laps.append(seconds) }.disabled(!running)
                Button("Reset") { seconds = 0; laps = []; running = false }
            }
            List(Array(laps.enumerated()), id: \.offset) { index, lap in
                HStack { Text("Lap \(index + 1)"); Spacer(); Text("\(lap)s").foregroundColor(.secondary) }
            }
            .listStyle(.plain)
        }
        .padding()
        .onReceive(ticker) { _ in if running { seconds += 1 } }
    }
}

struct UtilityTabs: View {
    var body: some View {
        TabView {
            CalculatorView().tabItem { Label("Calc", systemImage: "plus.slash.minus") }
            TimerView().tabItem { Label("Timer", systemImage: "timer") }
        }
    }
}

let symbolGalleryNames = ["plus", "minus", "xmark", "checkmark", "chevron.right", "chevron.left", "chevron.up", "chevron.down", "chevron.up.chevron.down",
    "arrow.right", "arrow.left", "arrow.up", "arrow.down", "arrow.clockwise", "magnifyingglass", "heart", "heart.fill", "star", "star.fill",
    "house", "house.fill", "person", "person.fill", "person.2", "gearshape", "trash", "trash.fill", "pencil", "square.and.pencil", "square.and.arrow.up",
    "paperplane", "paperplane.fill", "bubble.left", "bubble.right", "bell", "bell.fill", "envelope", "camera", "photo", "calendar", "clock", "timer",
    "ellipsis", "line.3.horizontal", "list.bullet", "folder", "folder.fill", "doc", "lock", "lock.fill", "eye", "bookmark", "bookmark.fill", "cart",
    "info.circle", "exclamationmark.triangle", "plus.circle", "plus.circle.fill", "xmark.circle", "xmark.circle.fill", "checkmark.circle",
    "checkmark.circle.fill", "checkmark.square", "checkmark.square.fill", "play.fill", "pause.fill", "stop.fill", "forward.fill", "backward.fill",
    "globe", "location", "location.fill", "mic", "wifi", "circle", "circle.fill", "square", "square.fill", "square.grid.2x2", "sun.max", "moon", "bolt", "bolt.fill",
    "link", "slider.horizontal.3", "speaker", "speaker.wave.1", "speaker.wave.2", "speaker.wave.3", "music.note", "not.a.symbol"]

struct SymbolGallery: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], spacing: 6) {
            ForEach(symbolGalleryNames, id: \.self) { name in
                Image(systemName: name).font(.system(size: 28)).frame(width: 40, height: 40)
            }
        }
        .padding(6)
    }
}
