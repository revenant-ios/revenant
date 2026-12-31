import SwiftUI

struct Card<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).foregroundColor(.ink).shadow(color: .white, radius: 0, x: 0, y: 1)
            content
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [.white, Color(white: 0.92)], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(white: 0.62), lineWidth: 1))
    }
}

struct RingView: View {
    var progress: Double
    var body: some View {
        ZStack {
            Circle().stroke(Color(white: 0.6), lineWidth: 12)
            Circle().stroke(LinearGradient(colors: [Color(white: 0.78), Color(white: 0.97)], startPoint: .top, endPoint: .bottom), lineWidth: 10)
            Circle().trim(from: 0, to: progress)
                .stroke(AngularGradient(gradient: Gradient(colors: [Color(red: 0.45, green: 0.68, blue: 0.96), Color(red: 0.10, green: 0.36, blue: 0.82)]), center: .center),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.6), value: progress)
            Text("\(Int(progress * 100))%").font(.system(size: 24, weight: .bold, design: .rounded))
        }
        .frame(width: 100, height: 100)
    }
}

struct DashboardView: View {
    @State private var progress = 0.3
    @State private var expanded = false
    @State private var tab = 0
    @GestureState private var pressing = false
    let columns = [GridItem(.adaptive(minimum: 80), spacing: 12)]

    var body: some View {
        TabView(selection: $tab) {
            ScrollView {
                VStack(spacing: 16) {
                    Card(title: "Progress") { RingView(progress: progress) }
                    Card(title: "Tiles") {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(0..<8) { index in
                                Glossy(shape: RoundedRectangle(cornerRadius: 12), top: Color(hue: Double(index) / 8, saturation: 0.6, brightness: 0.95),
                                       bottom: Color(hue: Double(index) / 8, saturation: 0.8, brightness: 0.65))
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(Text("\(index)").font(.title2).bold().foregroundColor(.white).shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: -1))
                            }
                        }
                    }
                    DisclosureGroup("More", isExpanded: $expanded) {
                        Text("Details").padding(.top, 4)
                    }
                    Button("Advance") { withAnimation { progress = min(1, progress + 0.1) } }
                        .buttonStyle(.borderedProminent)
                    GeometryReader { proxy in
                        Glossy(shape: Capsule(), top: Color(red: 0.62, green: 0.86, blue: 0.36), bottom: Color(red: 0.30, green: 0.62, blue: 0.12))
                            .frame(width: proxy.size.width * progress, height: 12)
                    }
                    .frame(height: 12)
                    Text("Hold")
                        .scaleEffect(pressing ? 1.2 : 1)
                        .gesture(LongPressGesture(minimumDuration: 0.3).updating($pressing) { value, state, _ in state = value })
                }
                .padding()
            }
            .background(Color.paper)
            .tabItem { Label("Home", systemImage: "house") }
            .tag(0)
            Text("Other").tabItem { Label("Other", systemImage: "star") }.tag(1)
        }
    }
}
