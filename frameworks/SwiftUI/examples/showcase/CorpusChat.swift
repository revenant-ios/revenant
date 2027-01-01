import SwiftUI

struct Message: Identifiable, Hashable {
    let id = UUID()
    var text: String
    var mine: Bool
    var date = Date()
}

struct BubbleShape: Shape {
    let mine: Bool
    func path(in rect: CGRect) -> Path {
        let radius = min(15, rect.height / 2), tail: CGFloat = 7
        let left: CGFloat = 0, right = rect.width - tail, bottom = rect.height
        var path = Path()
        path.move(to: CGPoint(x: left + radius, y: 0))
        path.addLine(to: CGPoint(x: right - radius, y: 0))
        path.addArc(center: CGPoint(x: right - radius, y: radius), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: right, y: bottom - 11))
        path.addQuadCurve(to: CGPoint(x: right + tail, y: bottom - 1), control: CGPoint(x: right + 1, y: bottom - 3))
        path.addQuadCurve(to: CGPoint(x: right - 6, y: bottom - 4), control: CGPoint(x: right - 1, y: bottom))
        path.addQuadCurve(to: CGPoint(x: right - radius, y: bottom), control: CGPoint(x: right - 9, y: bottom))
        path.addLine(to: CGPoint(x: left + radius, y: bottom))
        path.addArc(center: CGPoint(x: left + radius, y: bottom - radius), radius: radius, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.addLine(to: CGPoint(x: left, y: radius))
        path.addArc(center: CGPoint(x: left + radius, y: radius), radius: radius, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        guard !mine else { return path }
        return path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: rect.width, ty: 0))
    }
}

struct Bubble: View {
    let message: Message
    var body: some View {
        HStack {
            if message.mine { Spacer(minLength: 60) }
            Text(message.text)
                .font(.system(size: 16))
                .foregroundColor(.black)
                .padding(EdgeInsets(top: 7, leading: message.mine ? 12 : 19, bottom: 8, trailing: message.mine ? 19 : 12))
                .background(ZStack {
                    BubbleShape(mine: message.mine)
                        .fill(LinearGradient(colors: message.mine ? [Color(red: 0.76, green: 0.92, blue: 0.48), Color(red: 0.60, green: 0.86, blue: 0.24)]
                                                                  : [Color(white: 0.99), Color(white: 0.86)], startPoint: .top, endPoint: .bottom))
                    Capsule()
                        .fill(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                        .frame(height: 12)
                        .padding(EdgeInsets(top: 2, leading: message.mine ? 8 : 15, bottom: 0, trailing: message.mine ? 15 : 8))
                        .frame(maxHeight: .infinity, alignment: .top)
                    BubbleShape(mine: message.mine).stroke(Color.black.opacity(0.35), lineWidth: 1)
                })
                .shadow(color: .black.opacity(0.25), radius: 1, x: 0, y: 1)
                .contextMenu {
                    Button { UIPasteboard.general.string = message.text } label: { Label("Copy", systemImage: "doc.on.doc") }
                }
            if !message.mine { Spacer(minLength: 60) }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct ChatView: View {
    @State private var messages = [Message(text: "Hi", mine: false), Message(text: "Hey! Are we still meeting today?", mine: true),
                                    Message(text: "Yes, at six by the station. Bring the tickets, please.", mine: false), Message(text: "Done", mine: true)]
    @State private var draft = ""
    @Namespace private var bottom

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        Text("Today 9:41 AM").font(.system(size: 12, weight: .bold)).foregroundColor(Color.ink.opacity(0.7))
                            .shadow(color: .white, radius: 0, x: 0, y: 1)
                        ForEach(messages) { message in Bubble(message: message).id(message.id) }
                    }
                    .padding(8)
                }
                .onChange(of: messages.count) { _ in
                    withAnimation { proxy.scrollTo(messages.last?.id, anchor: .bottom) }
                }
            }
            HStack {
                TextField("Message", text: $draft)
                    .textFieldStyle(.roundedBorder)
                Button("Send", action: send)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .font(.system(size: 15, weight: .bold))
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(8)
            .background(SilverBar())
        }
        .navigationTitle("Chat")
        .background(Color.paper.ignoresSafeArea())
    }

    private func send() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            messages.append(Message(text: draft, mine: true))
        }
        draft = ""
    }
}

struct Inbox: View {
    @State private var items = (1...20).map { "Conversation \($0)" }
    @State private var search = ""
    @State private var selection: String?
    var filtered: [String] { search.isEmpty ? items : items.filter { $0.localizedCaseInsensitiveContains(search) } }

    var body: some View {
        NavigationStack {
            List(selection: $selection) {
                ForEach(filtered, id: \.self) { item in
                    NavigationLink(value: item) {
                        VStack(alignment: .leading) {
                            Text(item).font(.headline)
                            Text("Last message").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { items.removeAll { $0 == item } } label: { Label("Delete", systemImage: "trash") }
                    }
                }
                .onDelete { items.remove(atOffsets: $0) }
                .onMove { items.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain)
            .searchable(text: $search, prompt: "Search")
            .refreshable { try? await Task.sleep(nanoseconds: 100_000_000) }
            .navigationTitle("Inbox")
            .navigationDestination(for: String.self) { _ in ChatView() }
            .toolbar { EditButton() }
        }
    }
}
