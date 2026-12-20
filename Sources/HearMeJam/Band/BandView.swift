import AVFoundation
import SwiftUI

/// Bereich 03: Die Band. Gitarre spielen – die App nimmt 10 Sekunden auf, erkennt Tempo und Muster
/// und lässt dann ein passendes Schlagzeug mitspielen (siehe Band).
/// Unten links der Takt-Lauf, rechts das erkannte Muster und der Beat des Schlagzeugs.
struct BandView: View {
    @StateObject private var band = Band()

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            // Zehnmal pro Sekunde neu: Fortschritt der Aufnahme im Ring
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
                HStack(alignment: .center) {
                    hero(now: now)
                    Spacer()
                    VStack(spacing: 14 * ui) {
                        RecordButton(isRecording: band.isRunning, progress: listeningProgress(now: now),
                                     shortcut: KeyboardShortcut(.space, modifiers: [])) {
                            band.isRunning ? band.stop() : band.start()
                        }
                        Text(band.isRunning ? "STOP" : "START")
                            .font(Theme.label())
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            Spacer(minLength: 0)

            HStack(alignment: .top, spacing: 28 * ui) {
                BeatLane(band: band)
                    .frame(maxWidth: .infinity)
                PatternGrid(band: band)
            }
            .frame(height: 130 * ui)
            .padding(.bottom, 16 * ui)

            Hairline()
            bottomBar
        }
        .onDisappear { band.stop() }
    }

    // MARK: Große Anzeige

    private func hero(now: Double) -> some View {
        VStack(alignment: .leading, spacing: 18 * ui) {
            HStack(alignment: .lastTextBaseline, spacing: 14 * ui) {
                Text(headline)
                    .font(Theme.display(110))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.3)
                    .contentTransition(.numericText())
                if showsTempo {
                    Text("BPM")
                        .font(Theme.label(13))
                        .foregroundStyle(Theme.muted)
                    Spacer(minLength: 24 * ui)
                    SyncBadge(isSynced: isSynced)
                    CountAlong(band: band)
                }
            }
            .frame(width: 520 * ui, height: 128 * ui, alignment: .bottomLeading)
            .animation(.easeOut(duration: 0.2), value: headline)

            HStack(spacing: 10 * ui) {
                StatusDot(state: band.phase == .playing ? .playing : band.isRunning ? .recording : .idle)
                Text(status(now: now))
                    .foregroundStyle(statusIsProblem ? Theme.purple : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(Theme.label(11))
            .padding(.leading, 6 * ui)
        }
    }

    /// Wie bei einem DJ-Controller: Tempo und Takt sind erkannt, das Schlagzeug läuft synchron
    private var isSynced: Bool {
        band.phase == .playing
    }

    private var showsTempo: Bool {
        band.beat != nil && band.phase == .playing
    }

    private var headline: String {
        switch band.phase {
        case .idle: return "DEINE BAND"
        case .listening: return "HÖRT ZU …"
        case .playing: return band.beat.map { String(Int($0.bpm.rounded())) } ?? ""
        case .calibrating: return "LATENZ …"
        case .unavailable: return "NICHT VERFÜGBAR"
        }
    }

    private func status(now: Double) -> String {
        switch band.phase {
        case .idle:
            return band.calibrationMessage ?? "START DRÜCKEN UND GITARRE SPIELEN"
        case .listening:
            guard let since = band.recordingSince else { return "SPIEL LOS – DEIN ERSTER ANSCHLAG IST DIE 1" }
            if band.needsMore { return "NOCH KEIN KLARER TAKT · EINFACH WEITERSPIELEN" }
            let remaining = Int((Listener.recordingSeconds - (now - since)).rounded(.up))
            return "NIMMT AUF · NOCH \(max(1, remaining)) S · EINFACH WEITERSPIELEN"
        case .playing:
            let name = band.drumPattern?.name ?? ""
            let started = band.beat.map { $0.position(at: now) >= Double(band.firstBeat) } ?? false
            guard started else { return "TEMPO ERKANNT · SCHLAGZEUG SETZT BEI DER 1 EIN" }
            return "SCHLAGZEUG: \(name) · STOPP MIT LEERTASTE"
        case .calibrating:
            return "8 KLICKS · ÜBER LAUTSPRECHER STILL SEIN, MIT KOPFHÖRERN MITSPIELEN"
        case .unavailable(let message):
            return message.uppercased()
        }
    }

    private var statusIsProblem: Bool {
        if case .unavailable = band.phase { return true }
        return false
    }

    /// Ring um den Knopf: wie weit die Aufnahme ist
    private func listeningProgress(now: Double) -> Double {
        guard band.phase == .listening, let since = band.recordingSince else { return 0 }
        return band.needsMore ? 1 : min(1, (now - since) / Listener.recordingSeconds)
    }

    // MARK: Unten

    private var bottomBar: some View {
        HStack(spacing: 24 * ui) {
            HStack(spacing: 8 * ui) {
                Text("LATENZ").foregroundStyle(Theme.muted)
                Text(band.latency.map { "\(Int(($0 * 1000).rounded())) MS" } ?? "NICHT GEMESSEN")
                TextAction(title: "MESSEN") { band.measureLatency() }
                    .foregroundStyle(band.isRunning ? Theme.faint : Theme.purple)
                    .disabled(band.isRunning)
                    .help("Spielt 8 Klicks und misst, wie lange der Ton bis zum Mikrofon braucht")
            }
            HStack(spacing: 8 * ui) {
                Text("TEMPO").foregroundStyle(Theme.muted)
                TextAction(title: "½") { band.scaleTempo(by: 0.5) }
                    .help("Die App zählt doppelt so schnell wie du spielst")
                TextAction(title: "×2") { band.scaleTempo(by: 2) }
                    .help("Die App zählt halb so schnell wie du spielst")
            }
            .foregroundStyle(band.beat == nil ? Theme.faint : Color.white)
            .disabled(band.beat == nil)
            Spacer()
            HStack(spacing: 8 * ui) {
                Text(band.isRunning ? "STOPPEN" : "STARTEN").foregroundStyle(Theme.muted)
                KeyCap(text: "LEERTASTE")
            }
        }
        .font(Theme.label())
        .foregroundStyle(.white)
        .frame(height: 44 * ui)
    }
}

/// „SYNC“ wie auf einem DJ-Controller: leuchtet, sobald Tempo und Takt erkannt sind
private struct SyncBadge: View {
    let isSynced: Bool

    var body: some View {
        Text("SYNC")
            .font(Theme.label(11))
            .foregroundStyle(isSynced ? Color.white : Theme.muted)
            .padding(.horizontal, 10 * ui)
            .padding(.vertical, 4 * ui)
            .background(Capsule().fill(isSynced ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.clear)))
            .overlay(Capsule().strokeBorder(isSynced ? Color.clear : Theme.faint, lineWidth: 1))
            .animation(.easeOut(duration: 0.2), value: isSynced)
    }
}

/// Großes Mitzählen 1 2 3 4 neben dem Tempo: Der aktuelle Schlag leuchtet. Vor dem Einsatz des
/// Schlagzeugs zählt es so ein.
private struct CountAlong: View {
    @ObservedObject var band: Band

    var body: some View {
        TimelineView(.animation) { _ in
            let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
            let bars = Beat.beatsPerBar
            let current: Int? = band.beat.map { (Int($0.position(at: now).rounded(.down)) % bars + bars) % bars }
            HStack(alignment: .lastTextBaseline, spacing: 12 * ui) {
                ForEach(0..<bars, id: \.self) { index in
                    Text("\(index + 1)")
                        .font(Theme.display(64))
                        .foregroundStyle(index == current ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.faint))
                }
            }
        }
    }
}

/// Ein Takt in 16 Schritten: oben die Gitarre (wie oft dort angeschlagen wird), darunter der Beat,
/// den sich der Schlagzeuger dazu ausgedacht hat. Der Rahmen zeigt, wo im Takt es gerade ist.
private struct PatternGrid: View {
    @ObservedObject var band: Band

    var body: some View {
        TimelineView(.animation) { _ in
            let current = currentStep(now: AVAudioTime.seconds(forHostTime: mach_absolute_time()))
            VStack(alignment: .leading, spacing: 7 * ui) {
                HStack {
                    Text("MUSTER").foregroundStyle(Theme.muted)
                    Spacer()
                    Text(band.drumPattern?.name ?? (band.isRunning ? "BEAT NACH DER AUFNAHME" : ""))
                        .foregroundStyle(Theme.faint)
                        .lineLimit(1)
                }
                .font(Theme.label())
                .padding(.bottom, 5 * ui)
                row("GITARRE", band.guitar.hits.map { Float($0) }, isGuitar: true, current: current)
                row("HI-HAT", band.drumPattern?.hihat, isGuitar: false, current: current)
                row("SNARE", band.drumPattern?.snare, isGuitar: false, current: current)
                row("BASS", band.drumPattern?.kick, isGuitar: false, current: current)
            }
        }
        .frame(width: 300 * ui)
    }

    private func currentStep(now: Double) -> Int? {
        guard let beat = band.beat else { return nil }
        let step = Int((beat.position(at: now) * 4).rounded(.down))
        return (step % 16 + 16) % 16
    }

    private func row(_ title: String, _ values: [Float]?, isGuitar: Bool, current: Int?) -> some View {
        HStack(spacing: 0) {
            Text(title)
                .font(Theme.label(9))
                .foregroundStyle(Theme.muted)
                .frame(width: 58 * ui, alignment: .leading)
            HStack(spacing: 2 * ui) {
                ForEach(0..<16, id: \.self) { step in
                    cell(values?[step] ?? 0, isGuitar: isGuitar, isCurrent: step == current)
                        .padding(.leading, step % 4 == 0 && step > 0 ? 4 * ui : 0)
                }
            }
        }
    }

    private func cell(_ value: Float, isGuitar: Bool, isCurrent: Bool) -> some View {
        RoundedRectangle(cornerRadius: 2 * ui)
            .fill(fill(value, isGuitar: isGuitar))
            .overlay(RoundedRectangle(cornerRadius: 2 * ui)
                .strokeBorder(isCurrent ? Color.white.opacity(0.8) : .clear, lineWidth: 1))
            .frame(width: 12 * ui, height: 12 * ui)
    }

    /// Gitarre weiß, Schlagzeug Blau-Lila; je kräftiger bzw. häufiger, desto heller
    private func fill(_ value: Float, isGuitar: Bool) -> AnyShapeStyle {
        guard value > 0.05 else { return AnyShapeStyle(Theme.hairline) }
        if isGuitar { return AnyShapeStyle(Color.white.opacity(0.2 + 0.8 * Double(value))) }
        return AnyShapeStyle(Theme.accent.opacity(0.35 + 0.65 * Double(value)))
    }
}

/// Der Takt-Lauf: die letzten Sekunden laufen nach links durch. Striche sind die Schläge
/// (die „1“ jedes Takts hervorgehoben), Punkte deine Anschläge. Liegen die Punkte auf den
/// Strichen, hat die App deinen Rhythmus erfasst.
private struct BeatLane: View {
    @ObservedObject var band: Band

    /// Sichtbarer Ausschnitt: so viele Sekunden zurück und voraus
    private let past = 3.5
    private let ahead = 1.0

    var body: some View {
        TimelineView(.animation) { _ in
            let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
            VStack(alignment: .leading, spacing: 12 * ui) {
                HStack(spacing: 18 * ui) {
                    Text("TAKT").foregroundStyle(Theme.muted)
                    Spacer()
                    Text("● ANSCHLAG").foregroundStyle(Theme.faint)
                }
                .font(Theme.label())
                lane(now: now)
            }
        }
    }

    private func lane(now: Double) -> some View {
        Canvas { context, size in
            let start = now - past
            let width = size.width
            func x(_ time: Double) -> CGFloat { CGFloat((time - start) / (past + ahead)) * width }
            let middle = size.height / 2

            // Grundlinie und „jetzt“
            context.fill(Path(CGRect(x: 0, y: middle, width: width, height: 1)), with: .color(Theme.hairline))
            context.fill(Path(CGRect(x: x(now), y: 0, width: 1, height: size.height)), with: .color(Theme.muted))

            // Schläge
            let barShading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Theme.blue, Theme.purple]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height))
            let beatShading = GraphicsContext.Shading.color(Color.white.opacity(0.35))
            if let beat = band.beat {
                let first = Int(beat.position(at: start).rounded(.up))
                let last = Int(beat.position(at: now + ahead).rounded(.down))
                for number in stride(from: first, through: last, by: 1) {
                    let isBar = number % Beat.beatsPerBar == 0
                    let height: CGFloat = size.height * (isBar ? 0.9 : 0.5)
                    let left: CGFloat = x(beat.time(ofBeat: Double(number)))
                    let line = Path(CGRect(x: left, y: middle - height / 2, width: isBar ? 2 : 1, height: height))
                    context.fill(line, with: isBar ? barShading : beatShading)
                }
            }

            // Anschläge
            let radius = 4 * ui
            for strum in band.strums where strum >= start {
                let dot = Path(ellipseIn: CGRect(x: x(strum) - radius, y: middle - radius, width: radius * 2, height: radius * 2))
                context.fill(dot, with: .color(.white))
            }
        }
    }
}
