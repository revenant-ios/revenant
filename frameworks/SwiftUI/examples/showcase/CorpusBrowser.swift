import SwiftUI
import UIKit

struct WebPage: UIViewRepresentable {
    let html: String
    @Binding var loading: Bool

    func makeUIView(context: Context) -> UIWebView {
        let view = UIWebView()
        view.delegate = context.coordinator
        view.scalesPageToFit = true
        return view
    }

    func updateUIView(_ view: UIWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.loaded != html {
            context.coordinator.loaded = html
            view.loadHTMLString(html, baseURL: nil)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIWebViewDelegate {
        var parent: WebPage
        var loaded = ""
        init(_ parent: WebPage) { self.parent = parent }
        func webViewDidStartLoad(_ webView: UIWebView) { parent.loading = true }
        func webViewDidFinishLoad(_ webView: UIWebView) { parent.loading = false }
    }
}

struct BrowserView: View {
    @State private var address = "Welcome"
    @State private var loading = false
    @State private var history = ["Welcome"]
    @State private var showBookmarks = false

    var html: String { "<html><head><meta name='viewport' content='width=device-width'></head><body style='font-family:Georgia;margin:16px;background:#fdfcf7;color:#333'><h2 style='border-bottom:1px solid #ccc;padding-bottom:8px'>\(address)</h2><p style='line-height:1.5'>Page content for \(address).</p><p><a href='#'>Read more</a></p></body></html>" }

    var body: some View {
        NavigationView {
            WebPage(html: html, loading: $loading)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        TextField("Search or enter address", text: $address, onCommit: { history.append(address) })
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .font(.system(size: 15))
                            .foregroundColor(.black)
                            .frame(width: 304)
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button(action: back) { Image(systemName: "chevron.left") }.disabled(history.count < 2)
                        Spacer()
                        Button(action: { history.append(address) }) { Image(systemName: "arrow.clockwise") }
                        Spacer()
                        Button(action: { UIPasteboard.general.string = address }) { Image(systemName: "square.and.arrow.up") }
                        Spacer()
                        Button(action: { showBookmarks = true }) { Image(systemName: "bookmark") }
                    }
                }
        }
        .actionSheet(isPresented: $showBookmarks) {
            ActionSheet(title: Text("Bookmarks"), buttons: [.default(Text("Home")) { address = "Home" }, .default(Text("News")) { address = "News" }, .cancel()])
        }
    }

    private func back() {
        history.removeLast()
        address = history.last ?? "Welcome"
    }
}
