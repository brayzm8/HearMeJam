import SwiftUI

// Zeichnet das App-Icon (1024 × 1024) im Stil der App und speichert es als PNG.
// Aufruf über make-icon.sh

private let blue = Color(red: 0.16, green: 0.48, blue: 1.0)
private let purple = Color(red: 0.62, green: 0.26, blue: 1.0)

struct AppIcon: View {
    var body: some View {
        ZStack {
            // Kachel im macOS-Format: 824 pt mit abgerundeten Ecken, 100 pt Rand
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.02)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Grain().clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous)))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 2)
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 20, y: 12)

            // Ring wie beim Aufnahmeknopf, mit Fortschritt
            Circle()
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 6)
                .frame(width: 520, height: 520)
            Circle()
                .trim(from: 0, to: 0.68)
                .stroke(AngularGradient(colors: [blue, purple, blue], center: .center),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 512, height: 512)

            // Aufnahmepunkt
            Circle()
                .fill(LinearGradient(colors: [blue, purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 296, height: 296)
                .shadow(color: purple.opacity(0.45), radius: 40)
        }
        .frame(width: 1024, height: 1024)
    }
}

/// Feines Filmkorn wie im App-Hintergrund
private struct Grain: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 0x2545F4914F6CDD1D
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 33) / CGFloat(UInt64(1) << 31)
            }
            for _ in 0..<Int(size.width * size.height / 40) {
                let dot = CGRect(x: random() * size.width, y: random() * size.height, width: 2, height: 2)
                ctx.fill(Path(dot), with: .color(.white.opacity(Double(random()) * 0.06)))
            }
        }
    }
}

@main
struct RenderIcon {
    @MainActor static func main() {
        let renderer = ImageRenderer(content: AppIcon())
        renderer.scale = 1
        let rep = NSBitmapImageRep(cgImage: renderer.cgImage!)
        try! rep.representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }
}
