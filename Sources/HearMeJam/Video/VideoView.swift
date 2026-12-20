import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// Bereich 04: Video. Oben ein Link (oder eine Datei hierher ziehen), dann das Video mit dem
/// aktuellen Akkord, darunter die mitlaufende Tabulatur und das Griffbrett (siehe VideoStudio).
struct VideoView: View {
    /// Gehört dem Fenster (ContentView): Beim Wechsel auf einen anderen Reiter bleibt das Video erhalten
    @ObservedObject var studio: VideoStudio
    @FocusState private var linkFocused: Bool
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            linkBar
                .padding(.top, 10 * ui)

            // Alles, was mit der Zeit des Videos mitläuft
            TimelineView(.animation(paused: !studio.isPlaying)) { _ in
                let time = studio.displayTime
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: 22 * ui) {
                        videoArea(time: time)
                        infoPanel(time: time)
                    }
                    .frame(height: 164 * ui)
                    .padding(.top, 10 * ui)

                    TabStrip(tab: studio.tab, time: time) { studio.seek(to: $0) }
                        .frame(height: 70 * ui)
                        .padding(.top, 10 * ui)

                    FretboardView(tab: studio.tab, time: time)
                        .frame(height: 104 * ui)
                        .padding(.top, 6 * ui)
                }
            }
            Spacer(minLength: 0)

            Hairline()
            bottomBar
        }
        .background(shortcuts)
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 8 * ui)
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(6 * ui)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in studio.open(file: url) }
            }
            return true
        }
        .onDisappear { studio.pause() }
    }

    // MARK: Link-Feld

    private var linkBar: some View {
        HStack(spacing: 14 * ui) {
            Text("LINK")
                .font(Theme.label())
                .foregroundStyle(Theme.muted)
            TextField("", text: $studio.link,
                      prompt: Text("YOUTUBE-LINK EINFÜGEN ODER VIDEO HIERHER ZIEHEN").foregroundColor(Theme.faint))
                .textFieldStyle(.plain)
                .font(Theme.label(11))
                .foregroundStyle(.white)
                .focused($linkFocused)
                .onSubmit { analyze() }
            // Wer spielt im Video? Mit Band wird die Gitarre erst herausgetrennt
            HStack(spacing: 8 * ui) {
                TextAction(title: "GITARRE ALLEIN") { studio.withBand = false }
                    .foregroundStyle(studio.withBand ? Theme.muted : Theme.purple)
                    .help("Im Video spielt nur eine Gitarre – geht schneller")
                Text("·").foregroundStyle(Theme.faint)
                TextAction(title: "MIT BAND") { studio.withBand = true }
                    .foregroundStyle(studio.withBand ? Theme.purple : Theme.muted)
                    .help("Im Video spielt eine Band – die Gitarre wird erst von Gesang, Bass und Schlagzeug getrennt")
            }
            .disabled(studio.isBusy && studio.player == nil)
            Theme.hairline.frame(width: 1, height: 14 * ui)
            TextAction(title: "ANALYSIEREN") { analyze() }
                .foregroundStyle(studio.link.isEmpty ? Theme.faint : Theme.purple)
                .disabled(studio.link.isEmpty)
            TextAction(title: "DATEI …") { chooseFile() }
                .foregroundStyle(.white)
        }
        .font(Theme.label())
        .padding(.horizontal, 12 * ui)
        .frame(height: 34 * ui)
        .overlay(RoundedRectangle(cornerRadius: 4 * ui).stroke(linkFocused ? Theme.muted : Theme.faint, lineWidth: 1))
    }

    private func analyze() {
        linkFocused = false
        studio.openLink()
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .audio]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            studio.open(file: url)
        }
    }

    // MARK: Video

    private func videoArea(time: Double) -> some View {
        ZStack {
            Color.black
            if let player = studio.player {
                PlayerView(player: player)
            } else {
                Text(studio.isBusy ? "" : "KEIN VIDEO")
                    .font(Theme.label())
                    .foregroundStyle(Theme.faint)
            }
            if studio.player != nil && !studio.isPlaying && studio.phase == .ready {
                Image(systemName: "play.fill")
                    .font(.system(size: 26 * ui))
                    .foregroundStyle(.white.opacity(0.85))
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) { progressBar(time: time) }
        .frame(width: 164 * ui * 16 / 9, height: 164 * ui)
        .clipShape(RoundedRectangle(cornerRadius: 4 * ui))
        .overlay(RoundedRectangle(cornerRadius: 4 * ui).stroke(Theme.hairline, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { if studio.phase == .ready { studio.togglePlay() } }
    }

    /// Dünner Fortschrittsbalken unten im Video; Klicken springt an die Stelle
    private func progressBar(time: Double) -> some View {
        GeometryReader { geometry in
            let fraction = studio.duration > 0 ? min(1, time / studio.duration) : 0
            ZStack(alignment: .leading) {
                Color.white.opacity(0.15)
                Theme.accent.frame(width: geometry.size.width * fraction)
            }
            .frame(height: 3 * ui)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                guard studio.duration > 0 else { return }
                studio.seek(to: Double(value.location.x / geometry.size.width) * studio.duration)
            })
        }
        .frame(height: 12 * ui)
        .opacity(studio.duration > 0 ? 1 : 0)
    }

    // MARK: Rechts daneben: Akkord, nächster Akkord, Status

    private func infoPanel(time: Double) -> some View {
        let current = studio.tab?.chordIndex(at: time).map { studio.tab!.chords[$0] }
        let next = studio.tab?.nextChord(after: time)
        return VStack(alignment: .leading, spacing: 0) {
            Text(studio.title.isEmpty ? "AKKORD" : studio.title.uppercased())
                .font(Theme.label())
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .truncationMode(.middle)

            HStack(alignment: .lastTextBaseline, spacing: 18 * ui) {
                Text(headline(current, time: time))
                    .font(Theme.display(studio.phase == .ready ? 96 : 54))
                    .foregroundStyle(studio.phase == .ready && current == nil ? Theme.muted : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                if studio.phase == .ready, let current, let scale = studio.tab?.scale(at: time) {
                    // Stufe in der Tonart: vi = sechste Stufe, klein = Moll
                    VStack(alignment: .leading, spacing: 2 * ui) {
                        Text("STUFE")
                            .font(Theme.label(9))
                            .foregroundStyle(Theme.faint)
                        Text(scale.degree(of: current.chord))
                            .font(Theme.display(30))
                            .foregroundStyle(Theme.purple)
                    }
                }
                if studio.phase == .ready, let next {
                    VStack(alignment: .leading, spacing: 2 * ui) {
                        Text("DANACH")
                            .font(Theme.label(9))
                            .foregroundStyle(Theme.faint)
                        Text(next.chord.name)
                            .font(Theme.display(30))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .frame(height: 104 * ui, alignment: .bottomLeading)

            if studio.phase == .ready {
                playing(current, time: time)
                    .padding(.top, 6 * ui)
            }

            Spacer(minLength: 0)

            HStack(spacing: 10 * ui) {
                StatusDot(state: studio.isPlaying ? .playing : studio.isBusy ? .recording : .idle)
                Text(status(time: time))
                    .foregroundStyle(isProblem ? Theme.purple : .white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .font(Theme.label(10))
            .padding(.bottom, 4 * ui)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Wie gerade gespielt wird: geschlagen, gezupft oder Einzeltöne – und die Technik (Bend, Slide …)
    private func playing(_ current: GuitarTab.ChordSpan?, time: Double) -> some View {
        let sounding = studio.tab?.notes(at: time) ?? []
        let style = current?.style.name ?? (sounding.isEmpty ? "" : "EINZELTÖNE")
        // Technik des zuletzt eingesetzten Tons, solange er klingt
        let technique = sounding.filter { $0.technique != nil }.max { $0.note.start < $1.note.start }?.technique
        let scale = studio.tab?.scale(at: time)
        let hand = studio.tab?.hand(at: time)
        return HStack(spacing: 10 * ui) {
            Text(style).foregroundStyle(Theme.muted)
            if let scale {
                Text("· \(scale.name)\(hand.map { " · LAGE \($0)" } ?? "")")
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            if let technique {
                Text(technique.name)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8 * ui)
                    .padding(.vertical, 3 * ui)
                    .background(Capsule().fill(Theme.accent))
            }
        }
        .font(Theme.label(11))
        .frame(height: 20 * ui)
    }

    private func headline(_ current: GuitarTab.ChordSpan?, time: Double) -> String {
        switch studio.phase {
        case .idle: return "VIDEO REIN"
        case .loading: return "LÄDT …"
        case .analyzing(_, let fraction): return "HÖRT ZU … \(Int(fraction * 100)) %"
        case .ready:
            // Ohne Akkord (Melodie, Einzeltöne): der höchste Ton, der gerade klingt
            if let current { return current.chord.name }
            let highest = studio.tab?.notes(at: time).max { $0.note.pitch < $1.note.pitch }
            return highest.map { Guitar.noteNames[$0.note.pitch % 12] } ?? ""
        case .failed: return "HOPPLA"
        }
    }

    private func status(time: Double) -> String {
        switch studio.phase {
        case .idle:
            return "LINK EINFÜGEN UND ENTER – DIE APP HÖRT HERAUS, WAS GESPIELT WIRD"
        case .loading(let message):
            return message
        case .analyzing(let step, _):
            return "\(step) · DAS VIDEO KANNST DU SCHON ANSEHEN"
        case .ready:
            if let hint = studio.hint, !studio.isPlaying { return hint }
            let clock = "\(Self.clock(time)) / \(Self.clock(studio.duration))"
            return studio.isPlaying ? clock : "\(clock) · ABSPIELEN MIT LEERTASTE"
        case .failed(let message):
            return message.uppercased()
        }
    }

    private var isProblem: Bool {
        if case .failed = studio.phase { return true }
        return false
    }

    private static func clock(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: Unten

    private var bottomBar: some View {
        HStack(spacing: 24 * ui) {
            HStack(spacing: 12 * ui) {
                Text("TEMPO").foregroundStyle(Theme.muted)
                ForEach(VideoStudio.speeds, id: \.self) { speed in
                    TextAction(title: "\(Int(speed * 100)) %") { studio.speed = speed }
                        .foregroundStyle(studio.speed == speed ? Theme.purple : .white)
                }
            }
            if let bpm = studio.bpm {
                HStack(spacing: 8 * ui) {
                    Text("BPM").foregroundStyle(Theme.muted)
                    Text("\(Int((bpm * Double(studio.speed)).rounded()))")
                    if studio.speed != 1 {
                        Text("(ORIGINAL \(Int(bpm.rounded())))").foregroundStyle(Theme.faint)
                    }
                }
            }
            Spacer()
            HStack(spacing: 8 * ui) {
                Text("5 S").foregroundStyle(Theme.muted)
                KeyCap(text: "← →")
            }
            HStack(spacing: 8 * ui) {
                Text(studio.isPlaying ? "PAUSE" : "ABSPIELEN").foregroundStyle(Theme.muted)
                KeyCap(text: "LEERTASTE")
            }
        }
        .font(Theme.label())
        .foregroundStyle(.white)
        .frame(height: 44 * ui)
    }

    /// Tastenkürzel – nicht, während im Link-Feld getippt wird
    private var shortcuts: some View {
        Group {
            Button("") { studio.togglePlay() }.keyboardShortcut(.space, modifiers: [])
            Button("") { studio.skip(by: -5) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { studio.skip(by: 5) }.keyboardShortcut(.rightArrow, modifiers: [])
        }
        .disabled(linkFocused || studio.player == nil)
        .opacity(0)
        .allowsHitTesting(false)
    }
}

/// Das Video selbst, ohne die Bedienelemente von macOS (die stecken in unserer Oberfläche)
private struct PlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = NSColor.black.cgColor
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view.layer as? AVPlayerLayer)?.player = player
    }
}
