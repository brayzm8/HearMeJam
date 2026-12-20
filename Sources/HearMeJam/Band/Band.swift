import AVFoundation

/// Die Band: nimmt die Gitarre 10 Sekunden lang auf, erkennt daraus Tempo und Anschlagsmuster
/// (wie „Detect Tempo“ in FL Studio) und lässt dann ein passendes Schlagzeug mitspielen.
///
/// Mikrofon → OnsetDetector (Anschläge) → Aufnahme ab dem ersten Anschlag
///          → TempoDetector (Tempo, Takt) → StrumPattern (Muster) → Drummer (passender Beat)
///          → DrumKit (Schlagzeug)
///
/// Der erste Anschlag ist die „1“. Sobald das Schlagzeug spielt, hält es das Tempo wie ein
/// Drumcomputer, und das Mikrofon hört nicht mehr hin – so kann das Schlagzeug aus den
/// Lautsprechern nichts durcheinanderbringen. Für ein neues Tempo: stoppen und neu starten.
///
/// Alles bis zum Schlagzeug läuft direkt auf dem Audio-Thread des Mikrofons (siehe Listener),
/// damit nichts auf die Oberfläche warten muss. Die Oberfläche bekommt nur Kopien zum Anzeigen.
@MainActor
final class Band: ObservableObject {
    enum Phase: Equatable {
        case idle
        /// Wartet auf den ersten Anschlag, dann wird aufgenommen und das Tempo erkannt
        case listening
        /// Das Schlagzeug spielt mit (ab `firstBeat`)
        case playing
        /// Misst die Latenz mit Klicks
        case calibrating
        case unavailable(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var beat: Beat?
    /// Ab diesem Schlag spielt das Schlagzeug
    @Published private(set) var firstBeat = 0
    /// Zeitpunkte der letzten Anschläge (für die Anzeige)
    @Published private(set) var strums: [Double] = []
    /// Das erkannte Anschlagsmuster der Gitarre
    @Published private(set) var guitar = StrumPattern()
    /// Der Beat des Schlagzeugs; nil, solange noch aufgenommen wird
    @Published private(set) var drumPattern: DrumPattern?
    /// Erster Anschlag: ab hier wird aufgenommen (Sekunden, Uhr des Macs)
    @Published private(set) var recordingSince: Double?
    /// Die Aufnahme reichte noch nicht für einen Takt; es wird weiter aufgenommen
    @Published private(set) var needsMore = false
    /// Gemessene Latenz in Sekunden: um so viel spielt das Schlagzeug früher. nil = nie gemessen
    @Published private(set) var latency: Double?
    /// Ergebnis der letzten Messung, zum Anzeigen
    @Published private(set) var calibrationMessage: String?

    private static let latencyKey = "bandLatency"
    private let drums = DrumKit()
    private let listener: Listener
    private var microphoneID: UUID?

    var isRunning: Bool {
        phase == .listening || phase == .playing || phase == .calibrating
    }

    init() {
        listener = Listener(drums: drums)
        latency = UserDefaults.standard.object(forKey: Self.latencyKey) as? Double
    }

    func start() {
        stop()
        calibrationMessage = nil
        guard connect(correction: latency ?? 0) else { return }
        phase = .listening
    }

    func stop() {
        if let microphoneID {
            Microphone.shared.removeConsumer(microphoneID)
            let diagnostics = listener.finishDiagnostics()
            Task.detached(priority: .utility) { diagnostics.save() }
        }
        microphoneID = nil
        drums.stop()
        Microphone.shared.hearsInstruments = false
        if isRunning { phase = .idle }
        beat = nil
        strums = []
        guitar = StrumPattern()
        drumPattern = nil
        recordingSince = nil
        needsMore = false
    }

    /// Latenz messen: 8 Klicks abspielen und hören, wann sie ankommen. Über Lautsprecher hört das
    /// Mikrofon die Klicks selbst; mit Kopfhörern auf der Gitarre mit den Klicks mitspielen.
    /// Gemessen wird die ganze Kette: Ausgang (z. B. Bluetooth-Kopfhörer) plus Mikrofon.
    func measureLatency() {
        stop()
        calibrationMessage = nil
        guard connect(correction: 0) else { return }
        listener.startCalibration(clicks: 8, interval: 0.6)
        phase = .calibrating
    }

    /// Tempo halbieren (0.5) oder verdoppeln (2), falls die App doppelt oder halb so schnell zählt
    func scaleTempo(by factor: Double) {
        apply(listener.scaleTempo(by: factor))
    }

    /// Mikrofon und Schlagzeug verbinden; das Schlagzeug spielt um `correction` Sekunden früher.
    /// false bei einem Fehler (dann steht er in `phase`).
    private func connect(correction: Double) -> Bool {
        // Die Gitarre unverfälscht hören (ohne Stimm-Isolierung)
        Microphone.shared.hearsInstruments = true
        drums.setCorrection(correction)
        listener.reset(inputLatency: Microphone.shared.inputLatency, correction: correction)
        do {
            try drums.start()
        } catch {
            Microphone.shared.hearsInstruments = false
            phase = .unavailable("Kein Audio-Ausgang für das Schlagzeug.")
            return false
        }
        let listener = listener
        do {
            microphoneID = try Microphone.shared.addTimedConsumer { [weak self] buffer, time in
                guard let update = listener.process(buffer, time) else { return }
                Task { @MainActor in self?.apply(update) }
            }
        } catch {
            drums.stop()
            Microphone.shared.hearsInstruments = false
            phase = .unavailable("Mikrofon nicht verfügbar.")
            return false
        }
        return true
    }

    private func apply(_ update: Listener.Update) {
        if let result = update.calibration {
            finishCalibration(result)
            return
        }
        guard phase == .listening || phase == .playing else { return }
        beat = update.beat
        firstBeat = update.firstBeat
        strums = update.strums
        guitar = update.guitar
        drumPattern = update.pattern
        recordingSince = update.recordingSince
        needsMore = update.needsMore
        phase = update.pattern == nil ? .listening : .playing
    }

    private func finishCalibration(_ result: Listener.CalibrationResult) {
        guard phase == .calibrating else { return }
        stop()
        switch result {
        case .measured(let seconds):
            let clamped = min(0.4, max(-0.1, seconds))
            latency = clamped
            UserDefaults.standard.set(clamped, forKey: Self.latencyKey)
            calibrationMessage = "LATENZ \(Int((clamped * 1000).rounded())) MS – DAS SCHLAGZEUG SPIELT UM SO VIEL FRÜHER"
        case .failed:
            calibrationMessage = "NICHTS GEHÖRT – LAUTER STELLEN ODER MIT DEN KLICKS MITSPIELEN"
        }
    }
}

/// Der Teil der Band, der auf dem Audio-Thread läuft: Anschläge erkennen, aufnehmen, Tempo
/// erkennen, Schlagzeug stellen. Wird auch vom Main Actor benutzt, daher mit Sperre.
final class Listener: @unchecked Sendable {
    /// So lange wird ab dem ersten Anschlag aufgenommen, dann wird das Tempo erkannt
    static let recordingSeconds = 10.0
    /// Reicht die Aufnahme nicht, wird so viel später mit den letzten 10 Sekunden noch einmal versucht
    private static let retryInterval = 2.0
    /// So viele Anschläge braucht die Erkennung mindestens …
    private static let minimumStrums = 8
    /// … und so viel höher müssen die Schläge auf der Kurve liegen als der Durchschnitt (siehe TempoDetector)
    private static let minimumClarity = 1.2
    /// So lange ohne Anschlag gilt als Pause: Dann ist der nächste Anschlag wieder die „1“
    private static let pause = 3.0
    /// So weit vor dem ersten Anschlag beginnt die Auswertung (damit er ganz drin ist)
    private static let preRoll = 0.3

    enum CalibrationResult {
        /// Verzögerung in Sekunden
        case measured(Double)
        /// Zu wenig gehört
        case failed
    }

    /// Was die Oberfläche anzeigen soll
    struct Update {
        var beat: Beat?
        var firstBeat = 0
        var strums: [Double] = []
        var guitar = StrumPattern()
        var pattern: DrumPattern?
        var recordingSince: Double?
        var needsMore = false
        /// Nur gesetzt, wenn eine Latenz-Messung fertig ist
        var calibration: CalibrationResult?
    }

    private let drums: DrumKit
    private let lock = NSLock()
    private var detector: OnsetDetector?
    private var sampleRate = 48_000.0
    /// Aufnahme der letzten Sekunden und der Zeitpunkt ihres ersten Samples
    private var recording: [Float] = []
    private var recordingStart = 0.0
    /// Anschläge der letzten Sekunden
    private var heard: [OnsetDetector.Onset] = []
    /// Erster Anschlag nach dem Start oder einer Pause: die „1“, ab hier zählt die Aufnahme
    private var firstStrum: Double?
    /// Wann das Tempo erkannt werden soll
    private var nextDetection: Double?
    private var needsMore = false
    /// Die Anschläge, aus denen das Tempo erkannt wurde
    private var analyzed: [OnsetDetector.Onset] = []
    private var beat: Beat?
    private var guitar = StrumPattern()
    private var pattern: DrumPattern?
    private var firstBeat = 0
    private var inputLatency = 0.0
    /// Um so viele Sekunden spielt das Schlagzeug früher (gemessene Latenz)
    private var correction = 0.0
    /// Latenz-Messung: wann die Klicks zu hören sein sollten
    private var clicks: [Double]?
    private var diagnostics = BandDiagnostics()

    init(drums: DrumKit) {
        self.drums = drums
    }

    func reset(inputLatency: Double, correction: Double) {
        lock.lock(); defer { lock.unlock() }
        self.inputLatency = inputLatency
        self.correction = correction
        diagnostics = BandDiagnostics()
        detector = nil
        recording = []
        recordingStart = 0
        heard = []
        firstStrum = nil
        nextDetection = nil
        needsMore = false
        analyzed = []
        beat = nil
        guitar = StrumPattern()
        pattern = nil
        firstBeat = 0
        clicks = nil
    }

    /// Einen Puffer vom Mikrofon auswerten. nil, wenn sich nichts geändert hat.
    func process(_ buffer: AVAudioPCMBuffer, _ time: AVAudioTime) -> Update? {
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        let samples = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        let host = time.isHostTimeValid ? time.hostTime : mach_absolute_time()

        lock.lock(); defer { lock.unlock() }
        // Zeitstempel minus Verzögerung des Mikrofons = wann der Ton wirklich erklang
        let start = AVAudioTime.seconds(forHostTime: host) - inputLatency
        let end = start + Double(samples.count) / buffer.format.sampleRate
        if detector == nil {
            sampleRate = buffer.format.sampleRate
            detector = OnsetDetector(sampleRate: sampleRate)
            diagnostics.record(UnsafeBufferPointer(start: channel, count: 0), sampleRate: sampleRate, at: start)
            diagnostics.log(start, String(format: "Start · %.0f Hz · Mikrofon-Latenz %.1f ms · Schlagzeug %.1f ms früher",
                                          sampleRate, inputLatency * 1000, correction * 1000))
        }
        diagnostics.record(samples, sampleRate: sampleRate, at: start)

        // Das Schlagzeug spielt: nicht mehr hinhören – über Lautsprecher hörte das Mikrofon sonst
        // das Schlagzeug und hielte es für die Gitarre
        guard pattern == nil else { return nil }
        let onsets = detector!.process(samples, startTime: start)
        if clicks != nil { return calibrate(with: onsets, now: end) }

        for onset in onsets {
            diagnostics.log(onset.time, String(format: "Anschlag · Pegel %.0f dB · Stärke %.1f", onset.level, onset.strength))
        }
        record(samples, start: start)
        heard += onsets
        heard.removeAll { end - $0.time > Self.recordingSeconds + Self.preRoll + Self.retryInterval }

        if firstStrum != nil, let last = heard.last?.time, end - last > Self.pause {
            diagnostics.log(end, "Pause → der nächste Anschlag ist wieder die 1")
            firstStrum = nil
            nextDetection = nil
            needsMore = false
            return update()
        }
        if firstStrum == nil, let first = onsets.first {
            firstStrum = first.time
            nextDetection = first.time + Self.recordingSeconds
            diagnostics.log(first.time, "Erster Anschlag = die 1 · Aufnahme läuft")
        }
        guard let nextDetection, end >= nextDetection else { return onsets.isEmpty ? nil : update() }
        detectTempo(now: end)
        return update()
    }

    /// Ton an die Aufnahme anhängen; die letzten Sekunden bleiben. Bei einer Lücke (Mikrofon neu
    /// gestartet) beginnt die Aufnahme neu.
    private func record(_ samples: UnsafeBufferPointer<Float>, start: Double) {
        if abs(recordingStart + Double(recording.count) / sampleRate - start) > 0.05 {
            recording.removeAll(keepingCapacity: true)
            recordingStart = start
        }
        recording.append(contentsOf: samples)
        let keep = Int((Self.recordingSeconds + Self.preRoll + Self.retryInterval) * sampleRate)
        // In größeren Stücken kürzen, nicht bei jedem Puffer alles verschieben
        if recording.count > keep + Int(sampleRate) {
            let drop = recording.count - keep
            recording.removeFirst(drop)
            recordingStart += Double(drop) / sampleRate
        }
    }

    /// Tempo erkennen wie „Detect Tempo“: die Aufnahme ab dem ersten Anschlag (bei späteren Versuchen
    /// die letzten 10 Sekunden). Klappt es, setzt das Schlagzeug bei der nächsten „1“ ein.
    private func detectTempo(now: Double) {
        guard let firstStrum else { return }
        let from = max(recordingStart, firstStrum - Self.preRoll, now - Self.recordingSeconds - Self.preRoll)
        let offset = min(recording.count, max(0, Int(((from - recordingStart) * sampleRate).rounded())))
        let strums = heard.filter { $0.time >= from }
        let started = Date()
        let result = strums.count >= Self.minimumStrums
            ? TempoDetector.analyze(Array(recording[offset...]), sampleRate: sampleRate,
                                    startTime: recordingStart + Double(offset) / sampleRate,
                                    strums: strums.map(\.time), firstStrum: firstStrum)
            : nil
        let candidates = result?.candidates.map { String(format: "%.0f (%.2f)", $0.bpm, $0.score) }
            .joined(separator: ", ") ?? "–"
        guard let result, result.clarity >= Self.minimumClarity else {
            nextDetection = now + Self.retryInterval
            needsMore = true
            diagnostics.log(now, String(format: "Tempo-Erkennung: noch kein klarer Takt · %d Anschläge · Klarheit %.2f · Kandidaten %@ → weiter aufnehmen",
                                        strums.count, result?.clarity ?? 0, candidates))
            return
        }

        beat = result.beat
        analyzed = strums
        guitar = StrumPattern(onsets: strums, beat: result.beat)
        let groove = Drummer.groove(for: guitar, bpm: result.beat.bpm)
        pattern = groove
        // Mit Vorlauf, damit der erste Schlag sicher nicht verpasst wird
        firstBeat = Beat.nextBar(after: result.beat.position(at: now + 0.4))
        drums.update(beat: result.beat, firstBeat: firstBeat, pattern: groove)
        diagnostics.log(now, String(format: "Tempo erkannt · %.1f BPM · Klarheit %.2f · Kandidaten %@ · %d Anschläge · %.0f ms",
                                    result.beat.bpm, result.clarity, candidates, strums.count,
                                    Date().timeIntervalSince(started) * 1000))
        diagnostics.log(now, "Beat gewählt · \(groove.name) · Gitarre "
                        + (0..<16).map { guitar.hits[$0] >= 0.5 ? "x" : "." }.joined() + " · ab Schlag \(firstBeat)")
    }

    /// Mitschnitt der Sitzung zum Speichern (siehe BandDiagnostics)
    func finishDiagnostics() -> BandDiagnostics {
        lock.lock(); defer { lock.unlock() }
        return diagnostics
    }

    func scaleTempo(by factor: Double) -> Update {
        lock.lock(); defer { lock.unlock() }
        guard let old = beat else { return update() }
        // An einer „1“ festhalten: am Einsatz des Schlagzeugs oder am Anfang des laufenden Takts
        let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
        let bars = Int((old.position(at: now) / Double(Beat.beatsPerBar)).rounded(.down))
        let anchor = max(firstBeat, bars * Beat.beatsPerBar)
        let scaled = Beat(time: old.time(ofBeat: Double(anchor)), number: anchor, period: old.period / factor)
        beat = scaled
        guitar = StrumPattern(onsets: analyzed, beat: scaled)
        if pattern != nil { pattern = Drummer.groove(for: guitar, bpm: scaled.bpm) }
        drums.update(beat: scaled, firstBeat: firstBeat, pattern: pattern)
        diagnostics.log(now, String(format: "Tempo ×%.1f → %.1f BPM · %@", factor, scaled.bpm, pattern?.name ?? ""))
        return update()
    }

    // MARK: Latenz messen

    /// Klicks im Abstand von `interval` Sekunden, der erste in 0,8 s
    func startCalibration(clicks count: Int, interval: Double) {
        lock.lock(); defer { lock.unlock() }
        let beat = Beat(time: AVAudioTime.seconds(forHostTime: mach_absolute_time()) + 0.8, number: 0, period: interval)
        clicks = (0..<count).map { beat.time(ofBeat: Double($0)) }
        heard = []
        drums.update(beat: beat, firstBeat: 0, pattern: .metronome)
    }

    /// Sammelt, was nach den Klicks gehört wurde. Nach dem letzten Klick: Für jeden Klick der
    /// erste Ton danach (Klick aus dem Lautsprecher oder ein Anschlag); die typische Verzögerung zählt –
    /// aber nur, wenn die Klicks sich einig sind (sonst war es eher Gitarre).
    private func calibrate(with onsets: [OnsetDetector.Onset], now: Double) -> Update? {
        heard += onsets
        guard let clicks, let last = clicks.last, let first = clicks.first, now > last + 0.3 else { return nil }
        self.clicks = nil
        drums.update(beat: nil, firstBeat: 0, pattern: nil) // vor dem nächsten Klick aufhören

        let interval = clicks.count > 1 ? clicks[1] - first : 0.6
        let delays = clicks.compactMap { click in
            heard.first { $0.time > click - 0.05 && $0.time < click + min(0.3, interval - 0.05) }
                .map { $0.time - click }
        }.sorted()
        heard = []
        var result = Update()
        let median = delays.isEmpty ? 0 : delays[delays.count / 2]
        let agree = delays.filter { abs($0 - median) <= 0.015 }.count
        result.calibration = delays.count >= (clicks.count + 1) / 2 && agree >= delays.count - 1
            ? .measured(median) : .failed
        diagnostics.log(now, delays.isEmpty ? "Klicks: nichts gehört"
                        : "Klicks: " + delays.map { String(format: "%.0f", $0 * 1000) }.joined(separator: " ") + " ms")
        return result
    }

    private func update() -> Update {
        Update(beat: beat, firstBeat: firstBeat, strums: heard.map(\.time), guitar: guitar, pattern: pattern,
               recordingSince: firstStrum, needsMore: needsMore)
    }
}
