import SwiftUI

/// Skalierung der ganzen Oberfläche (1 = Originalgröße 760 × 480).
/// Alle Größen, Abstände und Schriften werden damit multipliziert.
let ui: CGFloat = 1.3

/// Farben und Schriften, die alle Bereiche teilen
enum Theme {
    static let background = Color(white: 0.02)
    static let blue = Color(red: 0.16, green: 0.48, blue: 1.0)
    static let purple = Color(red: 0.62, green: 0.26, blue: 1.0)
    static let accent = LinearGradient(colors: [blue, purple], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let muted = Color.white.opacity(0.45)
    static let faint = Color.white.opacity(0.18)
    static let hairline = Color.white.opacity(0.12)

    /// Kleine Labels in Monospace, z. B. „TAKE 01“
    static func label(_ size: CGFloat = 10) -> Font {
        .system(size: size * ui, weight: .medium, design: .monospaced)
    }

    /// Große, schmale Display-Schrift für Zahlen und Titel
    static func display(_ size: CGFloat) -> Font {
        .system(size: size * ui, weight: .black).width(.compressed)
    }
}

/// Feine Trennlinie
struct Hairline: View {
    var body: some View {
        Theme.hairline.frame(height: 1)
    }
}

/// Umrandete Taste, z. B. „LEERTASTE“
struct KeyCap: View {
    let text: String

    var body: some View {
        Text(text)
            .padding(.horizontal, 6 * ui)
            .padding(.vertical, 2 * ui)
            .overlay(RoundedRectangle(cornerRadius: 3 * ui).stroke(Theme.faint, lineWidth: 1))
    }
}

/// Runder Aufnahmeknopf: Punkt wird beim Aufnehmen zum Stopp-Quadrat, der Ring zeigt den Fortschritt.
struct RecordButton: View {
    let isRecording: Bool
    let progress: Double
    var shortcut: KeyboardShortcut? = nil
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(Color.white.opacity(hovering ? 0.5 : 0.22), lineWidth: 1)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(AngularGradient(colors: [Theme.blue, Theme.purple, Theme.blue], center: .center),
                            style: StrokeStyle(lineWidth: 2 * ui, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1)
                RoundedRectangle(cornerRadius: (isRecording ? 6 : 34) * ui, style: .continuous)
                    .fill(Theme.accent)
                    .frame(width: (isRecording ? 32 : 68) * ui, height: (isRecording ? 32 : 68) * ui)
            }
            .frame(width: 120 * ui, height: 120 * ui)
            .contentShape(Circle())
            .scaleEffect(hovering ? 1.03 : 1)
        }
        .buttonStyle(PressableStyle())
        .keyboardShortcut(shortcut)
        .help(isRecording ? "Aufnahme stoppen" : "Aufnahme starten")
        .onHover { hovering = $0 }
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: isRecording)
        .animation(.easeOut(duration: 0.2), value: hovering)
    }
}

/// Aufnahmedauer als Zeitleiste: Balken für jeden Pegelwert, darunter ein Lineal in Sekunden.
struct Timeline: View {
    enum Mode { case idle, recording, playing }

    let samples: [Float]
    let capacity: Int  // Anzahl Balken für die volle Dauer
    let seconds: Int   // Länge des Lineals
    let progress: Double // Position des Abspielkopfs, 0...1
    let mode: Mode
    var height: CGFloat = 72

    var body: some View {
        VStack(spacing: 8 * ui) {
            Canvas { ctx, size in
                let step = size.width / CGFloat(capacity)
                let barWidth = max(1, step * 0.5)
                let mid = size.height / 2
                let accent = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [Theme.blue, Theme.purple]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
                let playhead = size.width * progress

                for i in 0..<capacity {
                    let x = CGFloat(i) * step
                    guard i < samples.count else {
                        // Noch nicht aufgenommen: feine Grundlinie
                        ctx.fill(Path(CGRect(x: x, y: mid - 0.5, width: barWidth, height: 1)), with: .color(Theme.faint))
                        continue
                    }
                    let height = max(2, CGFloat(samples[i]) * size.height)
                    let bar = Path(roundedRect: CGRect(x: x, y: mid - height / 2, width: barWidth, height: height),
                                   cornerRadius: barWidth / 2)
                    switch mode {
                    case .recording: ctx.fill(bar, with: accent)
                    case .playing: ctx.fill(bar, with: x < playhead ? accent : .color(.white.opacity(0.3)))
                    case .idle: ctx.fill(bar, with: .color(.white.opacity(0.75)))
                    }
                }

                if mode != .idle {
                    ctx.fill(Path(CGRect(x: playhead, y: 0, width: 1, height: size.height)), with: .color(.white))
                }
            }
            .frame(height: height)

            ruler
        }
    }

    private var ruler: some View {
        HStack(spacing: 0) {
            ForEach(0..<seconds, id: \.self) { second in
                VStack(alignment: .leading, spacing: 4 * ui) {
                    Theme.faint.frame(width: 1, height: 5 * ui)
                    Text(String(format: "%02d", second))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .overlay(alignment: .trailing) {
            VStack(alignment: .trailing, spacing: 4 * ui) {
                Theme.faint.frame(width: 1, height: 5 * ui)
                Text(String(format: "%02d", seconds))
            }
        }
        .font(Theme.label(9))
        .foregroundStyle(Theme.muted)
    }
}

/// Segmentierte Pegelanzeige wie an einem Mischpult
struct LevelMeter: View {
    let level: Float
    private let segments = 16

    var body: some View {
        let lit = Int((level * Float(segments)).rounded())
        HStack(spacing: 2 * ui) {
            ForEach(0..<segments, id: \.self) { i in
                Rectangle()
                    .fill(i < lit ? (i >= segments - 3 ? Theme.purple : Color.white) : Theme.hairline)
                    .frame(width: 3 * ui, height: 9 * ui)
            }
        }
    }
}

/// Statuspunkt: blinkt bei der Aufnahme
struct StatusDot: View {
    enum State { case idle, recording, playing }
    let state: State

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let blinkOn = Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            Circle()
                .fill(color)
                .frame(width: 7 * ui, height: 7 * ui)
                .opacity(state == .recording && !blinkOn ? 0.25 : 1)
        }
        .frame(width: 7 * ui, height: 7 * ui)
    }

    private var color: Color {
        switch state {
        case .idle: return Theme.faint
        case .recording: return Theme.purple
        case .playing: return Theme.blue
        }
    }
}

/// Text-Button in Versalien, wird beim Überfahren unterstrichen
struct TextAction: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title).underline(hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Kleiner Ein/Aus-Schalter. Nur die Anzeige – geklickt wird auf das, wozu er gehört (z. B. die ganze Zeile).
struct OnOffSwitch: View {
    let isOn: Bool

    var body: some View {
        Capsule()
            .fill(isOn ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.hairline))
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(isOn ? Color.white : Theme.muted)
                    .padding(2 * ui)
            }
            .frame(width: 30 * ui, height: 17 * ui)
            .animation(.easeOut(duration: 0.2), value: isOn)
    }
}

/// Feines, statisches Filmkorn über der ganzen Fläche
struct Grain: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 0x2545F4914F6CDD1D
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 33) / CGFloat(UInt64(1) << 31)
            }
            for _ in 0..<Int(size.width * size.height / 50) {
                let dot = CGRect(x: random() * size.width, y: random() * size.height, width: 1, height: 1)
                ctx.fill(Path(dot), with: .color(.white.opacity(Double(random()) * 0.07)))
            }
        }
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
