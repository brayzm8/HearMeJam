import AVFoundation
import SwiftUI

/// Bereich 04: Video laden, heraushören, was gespielt wird, und synchron zum Video zeigen.
///
/// 1. **Laden:** Link oder Datei → Videodatei (VideoSource)
/// 2. **Gitarre heraustrennen** (MIT BAND): Demucs nimmt Gesang, Schlagzeug, Bass und Keyboard
///    heraus (GuitarSeparator), sonst hört die Tonerkennung alles mit
/// 3. **Hören:** mit Basic Pitch alle Töne erkennen (NoteTranscriber)
/// 4. **Tabulatur:** Akkorde und Griffe bestimmen, jedem Ton Saite und Bund geben (GuitarTab)
/// 5. **Tempo:** wie in der BAND (TempoDetector), aus der ganzen Aufnahme (das Schlagzeug hilft)
/// 6. **Abspielen:** Das Video läuft (auf Wunsch langsamer, ohne dass sich die Tonhöhe ändert);
///    Griffbrett und Tab-Leiste lesen laufend die Zeit des Videos ab und bleiben so synchron.
@MainActor
final class VideoStudio: ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading(String)
        /// Schritt („TRENNT DIE GITARRE …“) und Fortschritt 0…1
        case analyzing(String, Double)
        case ready
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published var link = ""
    @Published private(set) var player: AVPlayer?
    @Published private(set) var title = ""
    @Published private(set) var tab: GuitarTab?
    @Published private(set) var bpm: Double?
    @Published private(set) var duration = 0.0
    @Published private(set) var isPlaying = false
    /// Wiedergabe-Tempo: 1 = Original, 0.5 = halb so schnell
    @Published var speed: Float = 1 {
        didSet { if isPlaying { player?.rate = speed } }
    }

    static let speeds: [Float] = [0.5, 0.75, 1]

    /// Spielt im Video eine ganze Band? Dann wird die Gitarre erst herausgetrennt (gespeichert)
    @Published var withBand = UserDefaults.standard.object(forKey: "videoWithBand") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(withBand, forKey: "videoWithBand")
            if withBand != oldValue { reanalyze() }
        }
    }

    /// Hinweis nach der Analyse, z. B. dass die Gitarren-Trennung fehlt
    @Published private(set) var hint: String?

    /// Das geladene Video (für eine neue Analyse nach dem Umschalten)
    private var file: URL?

    private var task: Task<Void, Never>?
    private var endObserver: NSObjectProtocol?

    var isBusy: Bool {
        switch phase {
        case .loading, .analyzing: return true
        default: return false
        }
    }

    /// Stelle im Video, solange es steht (nach Pause oder Spulen) – damit die Anzeige auch dann mitgeht
    @Published private(set) var pausedTime = 0.0

    /// Stelle, die Griffbrett und Tab-Leiste zeigen
    var displayTime: Double { isPlaying ? currentTime : pausedTime }

    /// Aktuelle Stelle im Video in Sekunden
    var currentTime: Double {
        guard let player else { return 0 }
        let seconds = player.currentTime().seconds
        return seconds.isFinite ? seconds : 0
    }

    // MARK: Laden und analysieren

    /// Was im Link-Feld steht
    func openLink() {
        let text = link
        start { status in try await VideoSource.resolve(text, status: status) }
    }

    /// Eine Datei (ausgewählt oder hineingezogen)
    func open(file: URL) {
        link = file.path
        start { _ in file }
    }

    private func start(_ resolve: @escaping (@escaping @Sendable (String) -> Void) async throws -> URL) {
        task?.cancel()
        reset()
        phase = .loading("LÄDT VIDEO …")
        task = Task { [weak self] in
            do {
                let file = try await resolve { message in
                    Task { @MainActor in
                        if case .loading = self?.phase { self?.phase = .loading(message) }
                    }
                }
                try Task.checkCancellation()
                self?.prepare(file)
                await self?.analyze(file)
            } catch is CancellationError {
            } catch {
                self?.phase = .failed(error.localizedDescription)
            }
        }
    }

    /// Nach dem Umschalten (allein / mit Band) neu analysieren – das Video bleibt, wo es ist
    private func reanalyze() {
        guard let file, player != nil else { return }
        task?.cancel()
        tab = nil
        task = Task { [weak self] in await self?.analyze(file) }
    }

    private func analyze(_ file: URL) async {
        let separate = withBand && GuitarSeparator.isAvailable
        hint = withBand && !separate
            ? "OHNE GITARREN-TRENNUNG: ANDERE INSTRUMENTE STÖREN · EINRICHTEN MIT ./SETUP-GUITAR.SH" : nil
        phase = .analyzing(separate ? "TRENNT DIE GITARRE VON DER BAND" : "ERKENNT TÖNE UND AKKORDE", 0)
        do {
            let result = try await Self.analyze(file, separate: separate) { step, fraction in
                Task { @MainActor [weak self] in
                    if case .analyzing = self?.phase { self?.phase = .analyzing(step, fraction) }
                }
            }
            try Task.checkCancellation()
            tab = result.tab
            bpm = result.bpm
            duration = result.duration
            phase = result.tab.notes.isEmpty ? .failed("Keine Töne erkannt – ist im Video Gitarre zu hören?") : .ready
        } catch is CancellationError {
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func reset() {
        pause()
        player = nil
        tab = nil
        bpm = nil
        hint = nil
        file = nil
        pausedTime = 0
        title = ""
        duration = 0
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
    }

    /// Video schon zeigen, während noch analysiert wird
    private func prepare(_ file: URL) {
        let item = AVPlayerItem(url: file)
        // Langsamer abspielen, ohne dass es tiefer klingt
        item.audioTimePitchAlgorithm = .spectral
        player = AVPlayer(playerItem: item)
        self.file = file
        title = file.deletingPathExtension().lastPathComponent
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item,
                                                             queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.seek(to: 0)
            }
        }
    }

    /// Die eigentliche Arbeit, im Hintergrund. `separate`: erst die Gitarre heraustrennen.
    private nonisolated static func analyze(_ file: URL, separate: Bool,
                                            progress: @escaping @Sendable (String, Double) -> Void) async throws
        -> (tab: GuitarTab, bpm: Double?, duration: Double) {
        try await Task.detached(priority: .userInitiated) {
            let (mix, duration) = try await NoteTranscriber.loadAudio(from: file)
            guard duration > 1 else { throw VideoError.message("Das Video ist zu kurz") }
            // Die Trennung dauert am längsten (etwa ein Viertel der Videolänge), daher 80 % des Balkens
            var guitar = mix
            var done = 0.0
            if separate {
                let separated = try await GuitarSeparator.separate(file) { progress("TRENNT DIE GITARRE VON DER BAND", 0.8 * $0) }
                guitar = try await NoteTranscriber.loadAudio(from: separated).samples
                done = 0.8
            }
            let step = "ERKENNT TÖNE UND AKKORDE"
            progress(step, done)
            let transcriber = try NoteTranscriber.bundled()
            let notes = try transcriber.transcribe(guitar) { progress(step, done + (0.98 - done) * $0) }
            let tab = GuitarTab.addStrums(to: GuitarTab.arrange(notes, duration: duration),
                                          samples: guitar, sampleRate: NoteTranscriber.sampleRate)
            progress(step, 1)
            return (tab, tempo(of: mix, notes: tab.notes.map(\.note)), duration)
        }.value
    }

    /// Tempo wie in der BAND: 20 Sekunden ab dem ersten Ton auswerten
    private nonisolated static func tempo(of samples: [Float], notes: [Note]) -> Double? {
        guard let first = notes.map(\.start).min() else { return nil }
        let rate = NoteTranscriber.sampleRate
        let from = Int(first * rate), to = min(samples.count, from + Int(20 * rate))
        guard to - from > Int(6 * rate) else { return nil }
        // Anschläge: Tonanfänge, die näher als 50 ms beieinander liegen, zählen als einer
        var strums: [Double] = []
        for start in notes.map(\.start).sorted() where start >= first && start < first + 20 {
            if let last = strums.last, start - last < 0.05 { continue }
            strums.append(start)
        }
        guard strums.count >= 8,
              let result = TempoDetector.analyze(Array(samples[from..<to]), sampleRate: rate, startTime: first,
                                                 strums: strums, firstStrum: first),
              result.clarity >= 1.2 else { return nil }
        return result.beat.bpm
    }

    // MARK: Abspielen

    func togglePlay() {
        isPlaying ? pause() : play()
    }

    func play() {
        guard let player else { return }
        player.playImmediately(atRate: speed)
        isPlaying = true
    }

    func pause() {
        player?.pause()
        isPlaying = false
        pausedTime = currentTime
    }

    func seek(to seconds: Double) {
        let limit = duration > 0 ? duration : (player?.currentItem?.duration.seconds ?? 0)
        let target = max(0, min(seconds, limit.isFinite ? limit : seconds))
        pausedTime = target
        player?.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func skip(by seconds: Double) {
        seek(to: currentTime + seconds)
    }
}
