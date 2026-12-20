import AVFoundation
import AppKit

/// Nimmt Audio über das gemeinsame Mikrofon der App auf (bis zu `duration` Sekunden, auf Wunsch
/// mit Stimm-Isolierung, siehe Microphone) und spielt Aufnahmen ab.
@MainActor
final class AudioRecorder: NSObject, ObservableObject {
    enum State: Equatable {
        case idle, recording, finished, denied
        case failed(String)
    }

    static let tickInterval: TimeInterval = 0.05

    /// Maximale Aufnahmelänge in Sekunden
    let duration: TimeInterval
    /// Anzahl Pegelwerte für die ganze Aufnahme (einer pro Tick)
    var sampleCount: Int { Int(duration / Self.tickInterval) }

    @Published private(set) var state: State = .idle
    @Published private(set) var elapsed: TimeInterval = 0         // Sekunden seit Aufnahmestart
    @Published private(set) var level: Float = 0                  // aktueller Pegel 0...1
    @Published private(set) var waveform: [Float] = []            // Pegelverlauf der Aufnahme
    @Published private(set) var take = 0                          // Nummer der Aufnahme in dieser Sitzung
    @Published private(set) var playingURL: URL?                  // Datei, die gerade abgespielt wird
    @Published private(set) var playbackProgress: Double = 0      // 0...1
    @Published private(set) var lastRecording: URL?

    var isPlaying: Bool { playingURL != nil }

    private let folder: String?
    private let filePrefix: String
    private let keepsOnlyLatest: Bool
    /// Schreibt den Ton in die Datei und misst den Pegel, solange aufgenommen wird
    private var sink: RecordingSink?
    private var microphoneID: UUID?
    private var startedAt: Date?
    private var player: AVAudioPlayer?
    private var timer: Timer?

    /// - Parameters:
    ///   - folder: Unterordner in ~/Library/Application Support/HearMeJam (nil = direkt dort)
    ///   - filePrefix: Anfang des Dateinamens, z. B. „aufnahme“
    ///   - keepsOnlyLatest: true = beim Start einer Aufnahme alle älteren Dateien mit diesem Präfix löschen
    init(duration: TimeInterval, folder: String? = nil, filePrefix: String = "aufnahme", keepsOnlyLatest: Bool = false) {
        self.duration = duration
        self.folder = folder
        self.filePrefix = filePrefix
        self.keepsOnlyLatest = keepsOnlyLatest
        super.init()
    }

    /// Mikrofon-Berechtigung prüfen bzw. anfragen, dann aufnehmen.
    func start() {
        stopPlayback()
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            record()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                Task { @MainActor in
                    granted ? self.record() : (self.state = .denied)
                }
            }
        default:
            state = .denied
        }
    }

    func stop() {
        guard state == .recording else { return }
        finish(success: true)
    }

    /// Beendet Aufnahme und Wiedergabe, z. B. beim Wechsel des Bereichs
    func stopAll() {
        stop()
        stopPlayback()
    }

    /// Spielt `url` ab (ohne Angabe: die letzte Aufnahme) oder stoppt, falls sie schon läuft.
    func togglePlayback(_ url: URL? = nil) {
        guard let url = url ?? lastRecording else { return }
        let wasPlaying = playingURL == url
        stopPlayback()
        if !wasPlaying { play(url) }
    }

    func revealInFinder() {
        guard let url = lastRecording else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Aufnahmen sind nur temporär: löscht alle Audiodateien im App-Ordner (auch den Mitschnitt
    /// der letzten BAND-Sitzung). Wird beim Start und beim Beenden der App aufgerufen.
    nonisolated static func deleteAllRecordings() {
        let fileManager = FileManager.default
        guard let root = try? storageFolder() else { return }
        let files = (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for file in files where ["m4a", "wav", "txt"].contains(file.pathExtension) {
            try? fileManager.removeItem(at: file)
        }
    }

    /// ~/Library/Application Support/HearMeJam[/<Unterordner>], wird bei Bedarf angelegt
    nonisolated static func storageFolder(_ subfolder: String? = nil) throws -> URL {
        var dir = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("HearMeJam", isDirectory: true)
        if let subfolder { dir.appendPathComponent(subfolder, isDirectory: true) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func record() {
        do {
            let url = try newRecordingURL()
            let sink = RecordingSink(url: url)
            microphoneID = try Microphone.shared.addConsumer { buffer in sink.write(buffer) }
            self.sink = sink
            if keepsOnlyLatest { deleteRecordings(except: url) }
            lastRecording = url
            waveform = []
            elapsed = 0
            take += 1
            startedAt = Date()
            state = .recording
            startTimer()
        } catch {
            state = .failed("Mikrofon nicht verfügbar: \(error.localizedDescription)")
        }
    }

    private func play(_ url: URL) {
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.isMeteringEnabled = true
            player.play()
            self.player = player
            playingURL = url
            startTimer()
        } catch {
            state = .failed("Wiedergabe fehlgeschlagen: \(error.localizedDescription)")
        }
    }

    private func stopPlayback() {
        guard let player else { return }
        player.stop()
        self.player = nil
        playbackFinished()
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Self.tickInterval, repeats: true) { _ in
            Task { @MainActor in self.tick() }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        level = 0
    }

    private func tick() {
        if state == .recording, let sink, let startedAt {
            level = Self.normalize(sink.levelDB)
            if waveform.count < sampleCount { waveform.append(level) }
            elapsed = min(Date().timeIntervalSince(startedAt), duration)
            if elapsed >= duration { finish(success: true) }
        } else if let player, player.isPlaying {
            player.updateMeters()
            level = Self.normalize(player.averagePower(forChannel: 0))
            playbackProgress = player.duration > 0 ? player.currentTime / player.duration : 0
        }
    }

    /// dBFS (-160...0) grob auf 0...1 abbilden
    private static func normalize(_ db: Float) -> Float {
        max(0, min(1, (db + 50) / 50))
    }

    private func finish(success: Bool) {
        stopTimer()
        if let microphoneID { Microphone.shared.removeConsumer(microphoneID) }
        microphoneID = nil
        sink?.close() // schließt die Datei sauber ab
        sink = nil
        startedAt = nil
        state = success ? .finished : .failed("Aufnahme fehlgeschlagen.")
    }

    private func playbackFinished() {
        stopTimer()
        playingURL = nil
        playbackProgress = 0
    }

    /// Löscht alle eigenen Aufnahmen (<Präfix>-….m4a) im Ordner außer `keep`
    private func deleteRecordings(except keep: URL) {
        guard let dir = try? Self.storageFolder(folder),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return }
        for file in files where file.lastPathComponent.hasPrefix("\(filePrefix)-")
            && file.pathExtension == "m4a" && file.lastPathComponent != keep.lastPathComponent {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// <Ordner>/<Präfix>-<Zeitstempel>.m4a
    private func newRecordingURL() throws -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return try Self.storageFolder(folder)
            .appendingPathComponent("\(filePrefix)-\(formatter.string(from: Date())).m4a")
    }
}

extension AudioRecorder: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.player = nil
            self.playbackFinished()
        }
    }
}

/// Schreibt den Mikrofon-Ton in eine AAC-Datei (.m4a) und merkt sich den aktuellen Pegel.
/// `write` läuft auf dem Audio-Thread, der Rest auf dem Main Actor – daher mit Sperre.
private final class RecordingSink: @unchecked Sendable {
    private let lock = NSLock()
    private let url: URL
    private var file: AVAudioFile?
    private var isOpen = true
    private var currentLevel: Float = -160

    init(url: URL) {
        self.url = url
    }

    /// Pegel des zuletzt geschriebenen Puffers in dBFS (-160 = Stille, 0 = Maximum)
    var levelDB: Float {
        lock.lock(); defer { lock.unlock() }
        return currentLevel
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard isOpen else { return }
        // Datei erst beim ersten Puffer anlegen, dann ist das Format des Mikrofons bekannt
        if file == nil {
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: buffer.format.sampleRate,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            file = try? AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        }
        try? file?.write(from: buffer)

        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
        var sum: Float = 0
        for index in 0..<Int(buffer.frameLength) { sum += samples[index] * samples[index] }
        let rms = (sum / Float(buffer.frameLength)).squareRoot()
        currentLevel = rms > 0 ? 20 * log10(rms) : -160
    }

    /// Beendet das Schreiben; die Datei wird dabei abgeschlossen
    func close() {
        lock.lock(); defer { lock.unlock() }
        isOpen = false
        file = nil
    }
}
