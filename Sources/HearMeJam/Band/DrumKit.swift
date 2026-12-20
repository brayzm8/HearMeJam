import AVFoundation

/// Die Klänge, selbst erzeugt (keine fremden Samples): Bassdrum = tiefer Sinus, der nach unten
/// rutscht; Snare = kurzer Ton plus Rauschen; Hi-Hat = sehr kurzes, helles Rauschen;
/// Klick = kurzer hoher Ton (zum Messen der Latenz)
struct DrumSounds {
    let all: [[Float]]

    init(sampleRate: Double) {
        func make(seconds: Double, _ sample: (Double, Int) -> Double) -> [Float] {
            (0..<Int(seconds * sampleRate)).map { Float(sample(Double($0) / sampleRate, $0)) }
        }
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func noise() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(Int64(bitPattern: seed >> 1) % 2_000_001) / 1_000_000 - 1
        }

        var phase = 0.0
        let kick = make(seconds: 0.4) { t, _ in
            phase += 2 * .pi * (48 + 110 * exp(-t / 0.035)) / sampleRate
            return sin(phase) * exp(-t / 0.14) + (t < 0.002 ? noise() * 0.3 : 0)
        }

        var lastNoise = 0.0
        let snare = make(seconds: 0.25) { t, _ in
            let raw = noise()
            let bright = raw - lastNoise // nur die Höhen des Rauschens
            lastNoise = raw
            return sin(2 * .pi * 185 * t) * exp(-t / 0.05) * 0.5 + bright * exp(-t / 0.07) * 0.45
        }

        var previous = 0.0, previous2 = 0.0
        let hihat = make(seconds: 0.09) { t, _ in
            let raw = noise()
            let bright = raw - 2 * previous + previous2 // noch heller
            previous2 = previous
            previous = raw
            return bright * exp(-t / 0.018) * 0.12
        }

        let click = make(seconds: 0.02) { t, _ in sin(2 * .pi * 2000 * t) * (1 - t / 0.02) * 0.6 }

        all = [kick, snare, hihat, click]
    }
}

/// Spielt die Trommeln zum Takt. Läuft auf dem Audio-Thread: Für jedes Stück Ton, das gleich aus
/// dem Lautsprecher kommt, wird geprüft, welche Sechzehntel hineinfallen, und genau dort die
/// passende Trommel gestartet. So spielt das Schlagzeug auf den vorausberechneten Schlag –
/// nicht erst als Reaktion auf einen Anschlag (das wäre immer zu spät).
struct DrumSequencer {
    /// Was gespielt werden soll; kommt vom Listener
    struct Groove {
        var beat: Beat?
        /// Ab diesem Schlag spielt das Schlagzeug (die „1“ des nächsten Takts nach der Tempo-Erkennung)
        var firstBeat = 0
        /// nil = Schlagzeug still (noch am Zuhören)
        var pattern: DrumPattern?
        var volume: Float = 0.8
        /// Um so viele Sekunden früher spielen (gemessene Latenz, siehe Band.measureLatency)
        var correction = 0.0
    }

    private let sounds: DrumSounds
    private let sampleRate: Double
    /// Klingende Trommeln: welcher Klang, wie weit abgespielt (negativ = startet später im Puffer)
    private var voices: [(sound: Int, position: Int, gain: Float)] = []
    /// Zuletzt gespielter Sechzehntel (Schlag × 4 + Unterteilung)
    private var lastStep: Int?

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        sounds = DrumSounds(sampleRate: sampleRate)
    }

    /// Füllt `output` mit `frames` Samples, die ab `start` (Sekunden, Uhr des Macs) zu hören sind
    mutating func render(into output: UnsafeMutablePointer<Float>, frames: Int, start: Double, groove: Groove) {
        output.update(repeating: 0, count: frames)
        if let beat = groove.beat, let pattern = groove.pattern {
            schedule(beat: beat, pattern: pattern, firstBeat: groove.firstBeat, volume: groove.volume,
                     from: start, to: start + Double(frames) / sampleRate)
        } else {
            lastStep = nil // Pause: Angefangene Trommeln klingen noch aus
        }
        mix(into: output, frames: frames)
    }

    private mutating func schedule(beat: Beat, pattern: DrumPattern, firstBeat: Int, volume: Float,
                                   from start: Double, to end: Double) {
        let current = Int((beat.position(at: start) * 4).rounded(.up))
        // Takt hat sich verschoben (½ / ×2, neu eingezählt): ab jetzt weiterzählen
        if let last = lastStep, abs(last + 1 - current) > 2 { lastStep = nil }

        var step = max(lastStep.map { $0 + 1 } ?? current, firstBeat * 4)
        let rows = pattern.rows
        while true {
            let bar = ((step % 16) + 16) % 16
            // Shuffle: die Achtel zwischen den Schlägen kommt bei 2/3 statt in der Mitte
            let swing = pattern.swing && bar % 4 == 2 ? 1.0 / 6 : 0
            let time = beat.time(ofBeat: Double(step) / 4 + swing)
            guard time < end else { break }
            if time >= start - 0.03 { // sehr knapp verpasst: sofort spielen, sonst auslassen
                let offset = max(0, Int((time - start) * sampleRate))
                for (sound, row) in rows.enumerated() where row[bar] > 0 {
                    voices.append((sound, -offset, row[bar] * volume))
                }
            }
            lastStep = step
            step += 1
        }
    }

    private mutating func mix(into output: UnsafeMutablePointer<Float>, frames: Int) {
        for index in voices.indices {
            let sound = sounds.all[voices[index].sound]
            let gain = voices[index].gain
            let position = voices[index].position
            for frame in max(0, -position)..<frames {
                let sample = position + frame
                guard sample < sound.count else { break }
                output[frame] += sound[sample] * gain
            }
            voices[index].position += frames
        }
        voices.removeAll { $0.position >= sounds.all[$0.sound].count }
    }
}

/// Das Schlagzeug der App: eigene Audio-Engine nur für den Ausgang. Die Mikrofon-Engine bleibt
/// dabei unberührt (siehe Microphone: dort darf nichts an den Ausgang angeschlossen werden).
final class DrumKit: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var groove = DrumSequencer.Groove()
    /// Verzögerung des Ausgangs in Sekunden (beim Start gemessen; im Audio-Thread nicht nachfragen)
    private var outputLatency = 0.0
    private var isSetUp = false

    /// Neuer Takt, neues Tempo oder neuer Beat (vom Audio-Thread des Mikrofons aus)
    func update(beat: Beat?, firstBeat: Int, pattern: DrumPattern?) {
        lock.lock(); defer { lock.unlock() }
        groove.beat = beat
        groove.firstBeat = firstBeat
        groove.pattern = pattern
    }

    /// Um so viele Sekunden früher spielen (gemessene Latenz)
    func setCorrection(_ seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        groove.correction = seconds
    }

    func start() throws {
        if !isSetUp { setUp() }
        if !engine.isRunning { try engine.start() }
        let latency = engine.outputNode.presentationLatency
        lock.lock(); outputLatency = latency; lock.unlock()
    }

    func stop() {
        update(beat: nil, firstBeat: 0, pattern: nil)
        engine.stop()
    }

    private func setUp() {
        isSetUp = true
        let sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate > 0 ? sampleRate : 48_000, channels: 1)
        else { return }
        var sequencer = DrumSequencer(sampleRate: format.sampleRate)
        let source = AVAudioSourceNode(format: format) { [unowned self] _, timestamp, frameCount, bufferList in
            guard let output = UnsafeMutableAudioBufferListPointer(bufferList).first?.mData?
                .assumingMemoryBound(to: Float.self) else { return noErr }
            // Wann ist dieser Puffer zu hören? Zeitstempel des Puffers plus Verzögerung des Ausgangs
            let host = timestamp.pointee.mFlags.contains(.hostTimeValid) ? timestamp.pointee.mHostTime : mach_absolute_time()
            lock.lock()
            let current = groove, latency = outputLatency
            lock.unlock()
            // Spätere Startzeit = Trommeln landen früher im Puffer: so gleicht die Korrektur die Latenz aus
            let start = AVAudioTime.seconds(forHostTime: host) + latency + current.correction
            sequencer.render(into: output, frames: Int(frameCount), start: start, groove: current)
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
    }
}
