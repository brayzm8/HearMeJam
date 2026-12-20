import AVFoundation

/// Wandelt Sprache/Gesang live in Text um, mit Whisper (siehe WhisperEngine) – robust auch mit
/// Musik im Hintergrund. Hört über das gemeinsame Mikrofon der App mit (siehe Microphone),
/// z. B. parallel zur Aufnahme. Der Ton wird gesammelt und etwa jede Sekunde komplett neu
/// erkannt; Whisper verbessert dabei auch schon erkannte Wörter.
@MainActor
final class LiveTranscriber: ObservableObject {
    enum Status: Equatable {
        case idle, listening
        case preparing(String) // Whisper-Modell wird noch geladen; es wird trotzdem schon mitgehört
        case unavailable(String)
    }

    @Published private(set) var text = ""
    @Published private(set) var status: Status = .idle
    /// Nach `stop()` wird noch das Ende erkannt; erst danach ist `text` vollständig
    @Published private(set) var isFinishing = false

    /// Anmeldung beim gemeinsamen Mikrofon, solange zugehört wird
    private var microphoneID: UUID?
    private var wantsToListen = false
    private let audio = SampleBuffer()
    private var loop: Task<Void, Never>?
    /// Kennung der aktuellen Sitzung; späte Ergebnisse einer alten Sitzung werden ignoriert
    private var session: UUID?
    /// Text abgeschlossener Abschnitte (Whisper erkennt höchstens etwa 25 s am Stück)
    private var committed = ""

    /// Whisper erwartet 16 kHz
    nonisolated private static let sampleRate = 16_000
    /// Länger erkennt Whisper nicht am Stück (Fenster 30 s); danach beginnt ein neuer Abschnitt
    nonisolated private static let sectionLength = 25 * sampleRate

    /// Zuhören, bis `stop()` kommt. `locale` gibt die Sprache vor, z. B. „de-DE“
    func start(locale: Locale) {
        stop()
        text = ""
        committed = ""
        status = .idle
        isFinishing = false
        wantsToListen = true
        audio.removeAll()

        let session = UUID()
        self.session = session
        let language = locale.identifier.components(separatedBy: CharacterSet(charactersIn: "-_")).first

        do {
            microphoneID = try Microphone.shared.addConsumer(Self.collect(into: audio))
        } catch {
            status = .unavailable("Mikrofon für die Spracherkennung nicht verfügbar.")
            return
        }
        status = .listening
        Task {
            if await !WhisperEngine.shared.isReady, self.session == session {
                status = .preparing("Whisper-Modell wird geladen … (beim allerersten Mal ca. 1,5 GB)")
            }
        }
        runLoop(session: session, language: language)
    }

    /// Beendet das Mithören; das Ende wird noch erkannt (`isFinishing`)
    func stop() {
        wantsToListen = false
        if let microphoneID { Microphone.shared.removeConsumer(microphoneID) }
        microphoneID = nil
        isFinishing = loop != nil
        if status == .listening { status = .idle }
    }

    private func runLoop(session: UUID, language: String?) {
        loop = Task { [weak self] in
            var recognizedCount = 0
            while let self, self.session == session, !Task.isCancelled {
                let isLastPass = !self.wantsToListen
                let samples = self.audio.snapshot()
                // Neuer Ton da (mindestens eine halbe Sekunde)? Dann den ganzen Abschnitt neu erkennen
                if samples.count != recognizedCount, samples.count >= Self.sampleRate / 2 {
                    recognizedCount = samples.count
                    if let text = try? await WhisperEngine.shared.transcribe(samples, language: language),
                       self.session == session {
                        if case .preparing = self.status { self.status = self.wantsToListen ? .listening : .idle }
                        // Abschnitt voll: Text festhalten und mit leerem Puffer weitermachen
                        let sectionFull = samples.count >= Self.sectionLength
                        self.apply(text, sectionFull: sectionFull)
                        if sectionFull {
                            self.audio.removeFirst(samples.count)
                            recognizedCount = 0
                        }
                    }
                }
                if isLastPass { break }
                try? await Task.sleep(for: .milliseconds(700))
            }
            guard let self, self.session == session else { return }
            self.isFinishing = false
            self.loop = nil
            if case .preparing = self.status { self.status = .idle }
        }
    }

    private func apply(_ sectionText: String, sectionFull: Bool) {
        let combined = [committed, sectionText].filter { !$0.isEmpty }.joined(separator: " ")
        if sectionFull { committed = combined }
        if combined != text { text = combined }
    }

    /// Mikrofon-Ton (Mono, z. B. 48 kHz) auf 16 kHz umrechnen und sammeln; läuft auf dem Audio-Thread
    nonisolated private static func collect(into audio: SampleBuffer) -> @Sendable (AVAudioPCMBuffer) -> Void {
        let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(sampleRate),
                                   channels: 1, interleaved: false)!
        let state = ConverterBox()
        return { buffer in
            if state.converter == nil || state.converter?.inputFormat != buffer.format {
                state.converter = AVAudioConverter(from: buffer.format, to: target)
            }
            guard let converter = state.converter else { return }
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / buffer.format.sampleRate) + 1
            guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            let delivered = ConverterBox.Flag()
            var error: NSError?
            converter.convert(to: output, error: &error) { _, status in
                if delivered.value { status.pointee = .noDataNow; return nil }
                delivered.value = true
                status.pointee = .haveData
                return buffer
            }
            guard error == nil, let samples = output.floatChannelData?[0] else { return }
            audio.append(UnsafeBufferPointer(start: samples, count: Int(output.frameLength)))
        }
    }
}

/// Gesammelte Audio-Samples für Whisper; vom Audio-Thread befüllt, daher mit Sperre
private final class SampleBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = []

    func append(_ newSamples: UnsafeBufferPointer<Float>) {
        lock.lock(); defer { lock.unlock() }
        samples.append(contentsOf: newSamples)
    }

    func snapshot() -> [Float] {
        lock.lock(); defer { lock.unlock() }
        return samples
    }

    func removeFirst(_ count: Int) {
        lock.lock(); defer { lock.unlock() }
        samples.removeFirst(min(count, samples.count))
    }

    func removeAll() {
        lock.lock(); defer { lock.unlock() }
        samples.removeAll()
    }
}

/// Konverter für die Umrechnung auf 16 kHz; wird nur vom Audio-Thread benutzt
private final class ConverterBox: @unchecked Sendable {
    var converter: AVAudioConverter?

    /// Merkt sich, ob der Konverter den Puffer schon bekommen hat (jeder Puffer genau einmal)
    final class Flag: @unchecked Sendable {
        var value = false
    }
}
