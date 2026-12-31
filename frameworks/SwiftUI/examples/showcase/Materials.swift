import SwiftUI

extension Color {
    static let paper = Color(red: 0.87, green: 0.89, blue: 0.92)
    static let ink = Color(red: 0.22, green: 0.26, blue: 0.34)
}

struct Glossy<S: Shape>: View {
    let shape: S
    let top: Color
    let bottom: Color
    var edge = Color.black.opacity(0.55)
    var body: some View {
        ZStack {
            shape.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.45), location: 0), .init(color: .white.opacity(0.12), location: 0.5),
                                              .init(color: .clear, location: 0.501), .init(color: .clear, location: 1)],
                                      startPoint: .top, endPoint: .bottom))
            shape.stroke(edge, lineWidth: 1)
        }
    }
}

struct Photo: View {
    let name: String
    var side: CGFloat = 44
    private var tones: [Color] {
        let hues: [Double] = [0.58, 0.08, 0.36, 0.78, 0.12, 0.50, 0.96]
        let hue = hues[Int(name.unicodeScalars.first?.value ?? 0) % hues.count]
        return [Color(hue: hue, saturation: 0.28, brightness: 0.82), Color(hue: hue, saturation: 0.55, brightness: 0.52)]
    }
    var body: some View {
        Image(systemName: "person.fill")
            .font(.system(size: side * 0.62))
            .foregroundColor(Color.white.opacity(0.92))
            .frame(width: side - 6, height: side - 6)
            .background(LinearGradient(colors: tones, startPoint: .top, endPoint: .bottom))
            .padding(3)
            .background(Color.white)
            .border(Color(white: 0.72), width: 0.5)
            .shadow(color: Color.black.opacity(0.35), radius: 1.5, x: 0, y: 1)
    }
}

struct SilverBar: View {
    var body: some View {
        VStack(spacing: 0) {
            Color(white: 0.55).frame(height: 1)
            Color(white: 0.98).frame(height: 1)
            LinearGradient(colors: [Color(white: 0.92), Color(white: 0.70)], startPoint: .top, endPoint: .bottom)
        }
    }
}
