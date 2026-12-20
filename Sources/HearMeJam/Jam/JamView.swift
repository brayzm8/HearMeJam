import AVFoundation
import SwiftUI

/// Bereich 01: 10 Sekunden aufnehmen, dabei live transkribieren, danach den Song suchen
struct JamView: View {
    @ObservedObject var recorder: AudioRecorder
    @ObservedObject var transcriber: LiveTranscriber
    @ObservedObject var finder: SongFinder

    /// Sprache der Live-Transkription, bleibt über App-Starts erhalten
    @AppStorage("transcriptLanguage") private var language = "en-US"
    /// Stimm-Isolierung des Mikrofons (Gitarre & Hintergrund dämpfen), gilt auch für den Detektiv
    @AppStorage(Microphone.isolationKey) private var isolatesVoice = true
    @State private var showTokenSheet = false
    @State private var lyricsMatch: SongFinder.Match? // gesetzt = Songtext-Ansicht offen
    private static let languages = [(label: "EN", code: "en-US"), (label: "DE", code: "de-DE")]

    private var isRecording: Bool { recorder.state == .recording }

    var body: some View {
        Group {
            if let match = lyricsMatch {
                LyricsView(match: match) { lyricsMatch = nil }
            } else {
                jamContent
            }
        }
        .onChange(of: recorder.state) { state in
            switch state {
            case .recording:
                lyricsMatch = nil
                finder.reset()
                transcriber.start(locale: Locale(identifier: language))
            case .finished:
                transcriber.stop()
                // Kurz warten: das letzte Ergebnis der Spracherkennung kommt erst nach dem Stoppen
                Task {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    // Whisper erkennt nach dem Stoppen noch das Ende – darauf warten (höchstens 8 s)
                    for _ in 0..<40 where transcriber.isFinishing {
                        try? await Task.sleep(nanoseconds: 200_000_000)
                    }
                    finder.search(transcriber.text)
                }
            default:
                transcriber.stop()
            }
        }
        .onChange(of: isolatesVoice) { _ in
            Microphone.shared.restart() // Stimm-Isolierung sofort an/aus
        }
        .sheet(isPresented: $showTokenSheet) {
            GeniusTokenSheet(finder: finder) { finder.search(transcriber.text) }
        }
    }

    private var jamContent: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .center) {
                hero
                Spacer()
                VStack(spacing: 14 * ui) {
                    RecordButton(isRecording: isRecording,
                                 progress: isRecording ? recorder.elapsed / recorder.duration : 0,
                                 shortcut: KeyboardShortcut(.space, modifiers: [])) {
                        isRecording ? recorder.stop() : recorder.start()
                    }
                    Text(isRecording ? "STOP" : "REC")
                        .font(Theme.label())
                        .foregroundStyle(Theme.muted)
                }
                .disabled(recorder.isPlaying)
                .opacity(recorder.isPlaying ? 0.3 : 1)
                .animation(.easeOut(duration: 0.2), value: recorder.isPlaying)
            }
            Spacer(minLength: 0)

            Timeline(samples: recorder.waveform, capacity: recorder.sampleCount, seconds: Int(recorder.duration),
                     progress: timelineProgress, mode: timelineMode, height: 56 * ui)
                .padding(.bottom, 18 * ui)

            transcript
                .padding(.bottom, 8 * ui)

            Hairline()
            bottomBar
        }
    }

    // MARK: Große Anzeige: was gerade passiert, oder nach der Suche der erkannte Song

    private var hero: some View {
        VStack(alignment: .leading, spacing: 18 * ui) {
            if let match = shownMatch {
                Button { lyricsMatch = match } label: {
                    Text(match.title.uppercased())
                        .font(Theme.display(120))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.3)
                        .frame(width: 520 * ui, height: 128 * ui, alignment: .bottomLeading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .help("Songtext anzeigen")
                .id(match.id)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                Text(headline)
                    .font(Theme.display(120))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.3)
                    .frame(width: 520 * ui, height: 128 * ui, alignment: .bottomLeading)
                    .id(headline)
                    .transition(.opacity)
            }
            statusLine
                .font(Theme.label(11))
                .padding(.leading, 6 * ui)
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: shownMatch?.id)
        .animation(.easeOut(duration: 0.25), value: headline)
    }

    private var statusLine: some View {
        HStack(spacing: 10 * ui) {
            if let match = shownMatch {
                StatusDot(state: .playing)
                Text("ERKANNT").foregroundStyle(Theme.muted)
                Text(match.artist.uppercased())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                TextAction(title: "SONGTEXT →") { lyricsMatch = match }
                    .foregroundStyle(Theme.purple)
                if finder.matches.count > 1 {
                    Text("\(finder.selectedIndex + 1)/\(finder.matches.count)")
                        .foregroundStyle(Theme.muted)
                    TextAction(title: "‹") { step(-1) }
                        .foregroundStyle(.white)
                    TextAction(title: "›") { step(1) }
                        .foregroundStyle(.white)
                }
            } else if showsSearchStatus && finder.state == .searching {
                StatusDot(state: .recording)
                Text("SUCHT SONG …").foregroundStyle(.white)
            } else if showsSearchStatus && finder.state == .noMatch {
                StatusDot(state: .idle)
                Text("KEIN SONG GEFUNDEN").foregroundStyle(.white)
                Text("· ANDERE ZEILE PROBIEREN").foregroundStyle(Theme.muted)
            } else if showsSearchStatus && finder.state == .needsToken {
                StatusDot(state: .idle)
                Text("SONGSUCHE BRAUCHT EINEN GENIUS-TOKEN").foregroundStyle(.white)
                TextAction(title: "EINRICHTEN →") { showTokenSheet = true }
                    .foregroundStyle(Theme.purple)
            } else if showsSearchStatus, let searchError {
                StatusDot(state: .idle)
                Text(searchError.uppercased())
                    .foregroundStyle(Theme.purple)
                    .lineLimit(1)
                TextAction(title: "TOKEN PRÜFEN →") { showTokenSheet = true }
                    .foregroundStyle(.white)
            } else {
                StatusDot(state: dotState)
                Text(statusText)
                    .foregroundStyle(isFailed || recorder.state == .denied ? Theme.purple : .white)
            }
        }
    }

    // MARK: Live erkannter Text

    private var transcript: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16 * ui) {
            Text("TEXT")
                .font(Theme.label())
                .foregroundStyle(Theme.muted)
                .frame(width: 40 * ui, alignment: .leading)

            Group {
                if transcriber.text.isEmpty {
                    Text(transcriptPlaceholder)
                        .foregroundStyle(transcriptError != nil ? Theme.purple : Theme.muted)
                } else {
                    Text("“\(transcriber.text)”")
                        .foregroundStyle(.white)
                }
            }
            .font(.system(size: 17 * ui, design: .serif).italic())
            .lineLimit(2)
            .truncationMode(.head) // bei langem Text die neuesten Wörter zeigen
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8 * ui) {
                ForEach(Self.languages, id: \.code) { option in
                    TextAction(title: option.label) { language = option.code }
                        .foregroundStyle(language == option.code ? Color.white : Theme.faint)
                }
            }
            .font(Theme.label())
            .disabled(isRecording)
            .help("Sprache der Spracherkennung")
        }
        .frame(height: 50 * ui, alignment: .top)
    }

    // MARK: Unten: Aktionen und technische Angaben

    private var bottomBar: some View {
        HStack(spacing: 24 * ui) {
            if recorder.state == .finished {
                if let match = shownMatch {
                    TextAction(title: "SONGTEXT →") { lyricsMatch = match }
                    Spacer()
                } else {
                    Text(recorder.lastRecording?.deletingPathExtension().lastPathComponent.uppercased() ?? "")
                        .lineLimit(1)
                    Spacer()
                    Text(isolatesVoice ? "STIMME ISOLIERT · AAC · MONO" : "OHNE ISOLIERUNG · AAC · MONO").foregroundStyle(Theme.muted)
                }
                TextAction(title: "IM FINDER ↗") { recorder.revealInFinder() }
            } else if recorder.state == .denied {
                Text("MACOS BLOCKIERT DAS MIKROFON").foregroundStyle(Theme.muted)
                Spacer()
                TextAction(title: "EINSTELLUNGEN ↗") { recorder.openPrivacySettings() }
            } else {
                Text(String(format: "TAKE %02d", recorder.take))
                    .foregroundStyle(Theme.muted)
                Spacer()
                TextAction(title: isolatesVoice ? "ISOLIERUNG: AN" : "ISOLIERUNG: AUS") {
                    isolatesVoice.toggle()
                }
                .foregroundStyle(isolatesVoice ? Color.white : Theme.muted)
                .disabled(isRecording)
                .help("Hebt die Stimme hervor und dämpft Hintergrund wie die Gitarre")
                if isolatesVoice {
                    // Wie stark gefiltert wird, entscheidet der Mikrofonmodus von macOS
                    TextAction(title: "MODUS: \(microphoneModeName) ↗") {
                        AVCaptureDevice.showSystemUserInterface(.microphoneModes)
                    }
                    .foregroundStyle(AVCaptureDevice.preferredMicrophoneMode == .voiceIsolation ? Color.white : Theme.purple)
                    .help("Mikrofonmodus von macOS. „Stimmisolierung“ dämpft Instrumente am stärksten.")
                }
                if !isRecording {
                    TextAction(title: finder.hasToken ? "SONGSUCHE ✓" : "SONGSUCHE EINRICHTEN") { showTokenSheet = true }
                        .foregroundStyle(finder.hasToken ? Theme.muted : Color.white)
                }
                HStack(spacing: 8 * ui) {
                    Text(isRecording ? "STOPPEN" : "STARTEN").foregroundStyle(Theme.muted)
                    KeyCap(text: "LEERTASTE")
                }
            }
        }
        .font(Theme.label())
        .foregroundStyle(.white)
        .frame(height: 44 * ui)
    }

    // MARK: Abgeleitete Werte

    /// Mikrofonmodus, den der Nutzer in macOS für diese App gewählt hat
    private var microphoneModeName: String {
        switch AVCaptureDevice.preferredMicrophoneMode {
        case .voiceIsolation: return "STIMMISOLIERUNG"
        case .wideSpectrum: return "WEITES SPEKTRUM"
        default: return "STANDARD"
        }
    }

    /// Der gefundene Song, sobald die Aufnahme fertig und die Suche erfolgreich ist
    private var shownMatch: SongFinder.Match? {
        recorder.state == .finished && finder.state == .found ? finder.selected : nil
    }

    private var showsSearchStatus: Bool { recorder.state == .finished }

    private var searchError: String? {
        if case .failed(let message) = finder.state { return message }
        return nil
    }

    private func step(_ offset: Int) {
        let count = finder.matches.count
        finder.selectedIndex = (finder.selectedIndex + offset + count) % count
    }

    /// Große Überschrift, solange kein Song angezeigt wird
    private var headline: String {
        switch recorder.state {
        case .idle: return "SING EINEN SONG"
        case .recording: return "HÖRT ZU …"
        case .denied: return "KEIN MIKROFON"
        case .failed: return "FEHLER"
        case .finished:
            if transcriber.text.isEmpty { return "KEIN TEXT ERKANNT" }
            switch finder.state {
            case .idle, .searching, .found: return "SUCHT …"
            case .noMatch: return "KEIN TREFFER"
            case .needsToken: return "SONGSUCHE FEHLT"
            case .failed: return "SUCHE FEHLGESCHLAGEN"
            }
        }
    }

    private var timelineProgress: Double {
        if isRecording { return recorder.elapsed / recorder.duration }
        // Abspielkopf relativ zur Aufnahmelänge, die auch kürzer als die volle Dauer sein kann
        return recorder.playbackProgress * recorder.elapsed / recorder.duration
    }

    private var timelineMode: Timeline.Mode {
        if isRecording { return .recording }
        if recorder.isPlaying { return .playing }
        return .idle
    }

    private var dotState: StatusDot.State {
        if isRecording { return .recording }
        if recorder.isPlaying { return .playing }
        return .idle
    }

    private var isFailed: Bool {
        if case .failed = recorder.state { return true }
        return false
    }

    private var statusText: String {
        switch recorder.state {
        case .idle: return "BEREIT"
        case .recording: return "AUFNAHME LÄUFT"
        case .finished: return recorder.isPlaying ? "WIEDERGABE" : "GESPEICHERT"
        case .denied: return "KEIN MIKROFONZUGRIFF"
        case .failed(let message): return "FEHLER: \(message.uppercased())"
        }
    }

    private var transcriptError: String? {
        switch transcriber.status {
        case .unavailable(let message): return message
        default: return nil
        }
    }

    private var transcriptPlaceholder: String {
        if let transcriptError { return transcriptError }
        if case .preparing(let message) = transcriber.status { return message }
        if transcriber.isFinishing { return "Erkennt …" }
        if isRecording { return "Hört zu …" }
        if recorder.state == .finished { return "Kein Text erkannt." }
        return "Sprich oder sing während der Aufnahme – der erkannte Text erscheint hier."
    }
}
