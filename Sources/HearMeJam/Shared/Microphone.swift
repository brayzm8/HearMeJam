import AVFoundation

/// Gemeinsames Mikrofon der App: eine einzige Audio-Engine, deren Ton an mehrere Abnehmer
/// gleichzeitig geht (Aufnahme in eine Datei, Spracherkennung). Getrennte Zugriffe aufs Mikrofon
/// vertragen sich nicht mit der Stimm-Isolierung.
///
/// Stimm-Isolierung: Apples Sprachverarbeitung (wie bei FaceTime) hebt die Stimme hervor und
/// dämpft Hintergrund wie die Gitarre. Abnehmer bekommen immer einen Kanal (Mono).
///
/// Wie in einer DAW läuft das Mikrofon, solange die App offen ist (`activate()` beim Start):
/// Der Eingangspegel ist immer sichtbar, und der Mikrofonmodus von macOS lässt sich jederzeit
/// wählen – nicht erst während einer Aufnahme.
@MainActor
final class Microphone: ObservableObject {
    static let shared = Microphone()

    /// Aktueller Eingangspegel 0…1 (für die INPUT-Anzeige)
    @Published private(set) var level: Float = 0

    /// Schlüssel der Einstellung „Stimme isolieren“ (für @AppStorage in der Oberfläche)
    static let isolationKey = "isolatesVoice"

    /// Stimme isolieren? Standard: an. Gilt ab dem nächsten Start des Mikrofons.
    var isolatesVoice: Bool {
        UserDefaults.standard.object(forKey: Self.isolationKey) as? Bool ?? true
    }

    /// Instrumente unverändert hören (BAND-Bereich): Die Stimm-Isolierung dämpft gerade die Gitarre,
    /// deshalb ist sie dann vorübergehend aus – egal, was eingestellt ist. Wirkt sofort.
    var hearsInstruments = false {
        didSet { if hearsInstruments != oldValue { restart() } }
    }

    /// Verzögerung des Mikrofons in Sekunden: So lange vor dem Zeitstempel eines Puffers kam der Ton wirklich an
    var inputLatency: TimeInterval {
        engine.inputNode.presentationLatency
    }

    private let engine = AVAudioEngine()
    private let consumers = Consumers()
    private let meter = LevelBox()
    private var meterTimer: Timer?
    /// true = Mikrofon läuft dauerhaft, auch ohne Abnehmer
    private var keepsRunning = false
    /// Höchstens einmal pro Programmstart nach dem Mikrofonmodus fragen
    private var askedForVoiceIsolation = false

    private init() {
        // Headset oder Interface an-/abgesteckt: macOS stoppt dann die Engine – neu starten
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                               queue: .main) { [weak self] _ in
            Task { @MainActor in
                // Nur wenn macOS die Engine wirklich angehalten hat (eigene Neustarts lösen das auch aus)
                guard let self, !self.engine.isRunning else { return }
                self.restart()
            }
        }
    }

    /// Mikrofon dauerhaft einschalten (beim App-Start); fragt beim ersten Mal nach der Erlaubnis
    func activate() {
        keepsRunning = true
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            if !engine.isRunning { try? start() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                Task { @MainActor in
                    if granted, !self.engine.isRunning { try? self.start() }
                }
            }
        default:
            break // keine Erlaubnis: Aufnahme zeigt dann den Hinweis
        }
    }

    /// Einstellungen (z. B. Stimm-Isolierung) sofort übernehmen: Mikrofon kurz neu starten
    func restart() {
        guard engine.isRunning || keepsRunning || !consumers.isEmpty else { return }
        stopEngine()
        try? start()
    }

    /// Ton-Abnehmer anmelden; startet das Mikrofon bei Bedarf.
    /// Der Block läuft auf einem Audio-Thread und bekommt Mono-Puffer.
    func addConsumer(_ handler: @escaping @Sendable (AVAudioPCMBuffer) -> Void) throws -> UUID {
        try addTimedConsumer { buffer, _ in handler(buffer) }
    }

    /// Wie `addConsumer`, dazu der Zeitpunkt, zu dem der Puffer aufgenommen wurde
    /// (z. B. damit das Schlagzeug im BAND-Bereich genau im Takt spielt)
    func addTimedConsumer(_ handler: @escaping @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void) throws -> UUID {
        let id = UUID()
        consumers.add(id, handler)
        if !engine.isRunning {
            do {
                try start()
            } catch {
                consumers.remove(id)
                throw error
            }
        }
        return id
    }

    /// Abnehmer abmelden; ist es der letzte und läuft das Mikrofon nicht dauerhaft, geht es aus
    func removeConsumer(_ id: UUID) {
        consumers.remove(id)
        guard consumers.isEmpty, !keepsRunning, engine.isRunning else { return }
        stopEngine()
    }

    private func stopEngine() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        meterTimer?.invalidate()
        meterTimer = nil
        level = 0
    }

    private func start() throws {
        let isolation = isolatesVoice && !hearsInstruments
        do {
            try setIsolation(isolation)
            try startEngine()
            askForVoiceIsolationIfNeeded()
        } catch where isolation {
            // Mit Stimm-Isolierung klappt es nicht: lieber ohne, als gar keinen Ton
            try setIsolation(false)
            try startEngine()
        }
    }

    /// Wie stark gefiltert wird, entscheidet der Mikrofonmodus von macOS – und den darf nur der
    /// Nutzer wählen, nicht die App. Steht er noch nicht auf „Stimmisolierung“ (z. B. auf einem
    /// neuen Mac), die Auswahl von macOS öffnen. macOS merkt sich die Wahl danach für diese App.
    private func askForVoiceIsolationIfNeeded() {
        guard !askedForVoiceIsolation, engine.inputNode.isVoiceProcessingEnabled,
              AVCaptureDevice.preferredMicrophoneMode != .voiceIsolation else { return }
        askedForVoiceIsolation = true
        Task {
            // Kurz warten: Die Modi sind erst wählbar, wenn das Mikrofon wirklich läuft
            try? await Task.sleep(for: .milliseconds(600))
            AVCaptureDevice.showSystemUserInterface(.microphoneModes)
        }
    }

    /// Wichtig: `engine.mainMixerNode` hier nicht anfassen. Das legt für den Ausgang ein Format
    /// fest, das nicht zur Sprachverarbeitung passt – dann startet die Engine nicht (Fehler -10875).
    private func setIsolation(_ enabled: Bool) throws {
        let input = engine.inputNode
        if input.isVoiceProcessingEnabled != enabled {
            try input.setVoiceProcessingEnabled(enabled)
        }
        if enabled, #available(macOS 14.0, *) {
            // Andere Audio-Ausgaben (z. B. Musik zum Mitsingen) nicht leiser machen
            input.voiceProcessingOtherAudioDuckingConfiguration =
                AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min)
        }
    }

    private func startEngine() throws {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0,
              let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: format.sampleRate,
                                       channels: 1, interleaved: false) else {
            throw MicrophoneError.noInput
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format,
                         block: Self.tap(to: consumers, meter: meter, mono: mono))
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        startMeter()
    }

    /// Pegel 20-mal pro Sekunde an die Oberfläche geben
    private func startMeter() {
        meterTimer?.invalidate()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                // dBFS (-160…0) grob auf 0…1 abbilden, wie bei der Aufnahme
                let level = max(0, min(1, (self.meter.levelDB + 50) / 50))
                if level != self.level { self.level = level }
            }
        }
    }

    /// Wird von Apple auf einem Audio-Thread aufgerufen, deshalb außerhalb des Main Actors erzeugt.
    /// Mit Stimm-Isolierung liefert das Mikrofon mehrere gleiche Kanäle; der erste genügt.
    nonisolated private static func tap(to consumers: Consumers, meter: LevelBox, mono: AVAudioFormat) -> AVAudioNodeTapBlock {
        { buffer, time in
            guard let source = buffer.floatChannelData,
                  let copy = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buffer.frameLength),
                  let target = copy.floatChannelData else { return }
            copy.frameLength = buffer.frameLength
            target[0].update(from: source[0], count: Int(buffer.frameLength))
            meter.measure(copy)
            consumers.deliver(copy, time)
        }
    }
}

/// Die angemeldeten Abnehmer; wird vom Audio-Thread und vom Main Actor benutzt, daher mit Sperre
private final class Consumers: @unchecked Sendable {
    private let lock = NSLock()
    private var handlers: [UUID: @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void] = [:]

    var isEmpty: Bool {
        lock.lock(); defer { lock.unlock() }
        return handlers.isEmpty
    }

    func add(_ id: UUID, _ handler: @escaping @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void) {
        lock.lock(); defer { lock.unlock() }
        handlers[id] = handler
    }

    func remove(_ id: UUID) {
        lock.lock(); defer { lock.unlock() }
        handlers[id] = nil
    }

    func deliver(_ buffer: AVAudioPCMBuffer, _ time: AVAudioTime) {
        lock.lock()
        let current = Array(handlers.values)
        lock.unlock()
        for handler in current { handler(buffer, time) }
    }
}

/// Pegel des zuletzt gehörten Puffers in dBFS; vom Audio-Thread geschrieben, daher mit Sperre
private final class LevelBox: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Float = -160

    var levelDB: Float {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    func measure(_ buffer: AVAudioPCMBuffer) {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
        var sum: Float = 0
        for index in 0..<Int(buffer.frameLength) { sum += samples[index] * samples[index] }
        let rms = (sum / Float(buffer.frameLength)).squareRoot()
        lock.lock(); current = rms > 0 ? 20 * log10(rms) : -160; lock.unlock()
    }
}

enum MicrophoneError: LocalizedError {
    case noInput

    var errorDescription: String? { "Kein Mikrofon-Eingang gefunden." }
}
