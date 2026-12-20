import Accelerate
import Foundation

/// Erkennt Anschläge auf der Gitarre – auch in durchklingenden Akkorden. Alle 10 ms wird das Spektrum
/// betrachtet (wie laut jede Tonhöhe gerade ist). Ein Anschlag ist, wenn viele Tonhöhen auf einmal
/// lauter werden („spektraler Fluss“). Das klappt besser als nur auf die Gesamtlautstärke zu achten:
/// Ein neuer Akkord bringt neue Töne, auch wenn der alte noch laut nachklingt.
struct OnsetDetector {
    /// Ein erkannter Anschlag
    struct Onset: Equatable {
        /// Zeitpunkt in Sekunden (Uhr des Macs, wie `AVAudioTime.seconds(forHostTime:)`)
        let time: Double
        /// Wie deutlich: so viel stärker als der übliche Fluss der letzten Sekunde
        let strength: Float
        /// Wie laut (dB). Abschläge sind lauter als Aufschläge – daran erkennt StrumPattern die Betonungen.
        var level: Float
    }

    /// So viel stärker als der übliche Fluss muss es sein (plus `minimumFlux`)
    static let sensitivity: Float = 1.6
    static let minimumFlux: Float = 2
    /// Leiser zählt nicht (Raumrauschen), dBFS
    static let noiseGate: Float = -60
    /// Mindestabstand zweier Anschläge in Sekunden (schneller schrammelt niemand)
    static let minimumGap = 0.09
    /// Der Fluss ist am größten, kurz bevor der Anschlag die Fenstermitte erreicht; so viel später als
    /// die Fenstermitte liegt der eigentliche Anschlag (mit Klicks gemessen)
    static let timingOffset = 0.009

    private let spectrum: Spectrum
    private let sampleRate: Double
    /// Abstand der Fenster in Samples (~10 ms)
    private let hop: Int
    /// Gesammelte Samples (mindestens ein Fenster) und die Zeit des ersten davon
    private var buffer: [Float] = []
    private var bufferStart = 0.0
    /// Spektrum des vorigen Fensters (zusammengedrückt), zum Vergleich
    private var previous: [Float]
    /// Fluss der letzten Sekunde, für die übliche Höhe
    private var recentFlux: [Float] = []
    /// Die letzten Fenster: ein Anschlag ist ein Gipfel unter seinen Nachbarn (zwei davor, zwei danach)
    private var frames: [(time: Double, flux: Float, threshold: Float, level: Float)] = []
    private var lastOnset = -Double.infinity

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        hop = max(64, Int(sampleRate / 100))
        spectrum = Spectrum(sampleRate: sampleRate)
        previous = Array(repeating: 0, count: spectrum.bins)
    }

    /// Neue Samples auswerten; `startTime` ist der Zeitpunkt des ersten Samples
    mutating func process(_ samples: UnsafeBufferPointer<Float>, startTime: Double) -> [Onset] {
        // Lücke im Ton (z. B. Mikrofon neu gestartet): Rest verwerfen, neu ansetzen
        let expected = bufferStart + Double(buffer.count) / sampleRate
        if buffer.isEmpty || abs(startTime - expected) > 0.05 {
            buffer.removeAll(keepingCapacity: true)
            bufferStart = startTime
        }
        buffer.append(contentsOf: samples)

        var onsets: [Onset] = []
        var position = 0
        while buffer.count - position >= Spectrum.size {
            let windowStart = bufferStart + Double(position) / sampleRate
            let heard = buffer.withUnsafeBufferPointer {
                spectrum.magnitudes(of: UnsafeBufferPointer(rebasing: $0[position..<(position + Spectrum.size)]))
            }
            if let onset = analyze(heard, windowStart: windowStart) {
                onsets.append(onset)
            }
            position += hop
        }
        buffer.removeFirst(position)
        bufferStart += Double(position) / sampleRate
        return onsets
    }

    /// Ein Fenster auswerten; gibt einen Anschlag zurück, sobald feststeht, dass zwei Fenster vorher einer war
    private mutating func analyze(_ heard: [Float], windowStart: Double) -> Onset? {
        // Fluss: wie viel lauter die Tonhöhen geworden sind (zusammengedrückt, damit leise Töne mitzählen)
        var flux: Float = 0, energy: Float = 0
        for bin in heard.indices {
            let compressed = Spectrum.compress(heard[bin])
            flux += max(0, compressed - previous[bin])
            previous[bin] = compressed
            energy += heard[bin] * heard[bin]
        }
        let level = spectrum.decibels(energy: energy)

        recentFlux.append(flux)
        if recentFlux.count > 100 { recentFlux.removeFirst() }
        let usual = recentFlux.sorted()[recentFlux.count / 2]
        let center = windowStart + Double(Spectrum.size / 2) / sampleRate + Self.timingOffset
        frames.append((center, flux, usual * Self.sensitivity + Self.minimumFlux, level))
        if frames.count > 5 { frames.removeFirst() }

        // Gipfel in der Mitte der letzten fünf Fenster?
        guard frames.count == 5 else { return nil }
        let candidate = frames[2]
        guard candidate.flux > candidate.threshold,
              frames.allSatisfy({ $0.flux <= candidate.flux }),
              frames[2...].map(\.level).max() ?? candidate.level >= Self.noiseGate,
              candidate.time - lastOnset >= Self.minimumGap else { return nil }
        lastOnset = candidate.time
        return Onset(time: candidate.time, strength: candidate.flux / max(candidate.threshold, 0.001),
                     level: frames[2...].map(\.level).max() ?? candidate.level)
    }
}

/// Spektrum eines Fensters (2048 Samples, ~43 ms) bis 5 kHz – für den OnsetDetector und den TempoDetector gleich
struct Spectrum {
    static let size = 2048
    static let maximumFrequency = 5000.0

    /// Anzahl der Tonhöhen (Frequenz-Bins) bis zur Höchstfrequenz
    let bins: Int
    private let fft: vDSP.FFT<DSPSplitComplex>
    private let window: [Float]

    init(sampleRate: Double) {
        bins = min(Self.size / 2, Int(Self.maximumFrequency / (sampleRate / Double(Self.size))))
        fft = vDSP.FFT(log2n: vDSP_Length(log2(Double(Self.size))), radix: .radix2, ofType: DSPSplitComplex.self)!
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: Self.size, isHalfWindow: false)
    }

    /// Wie laut jede Tonhöhe im Fenster ist (Betrag, ohne die Gleichspannung)
    func magnitudes(of samples: UnsafeBufferPointer<Float>) -> [Float] {
        var frame = [Float](repeating: 0, count: Self.size)
        vDSP.multiply(samples, window, result: &frame)
        var real = [Float](repeating: 0, count: Self.size / 2)
        var imaginary = [Float](repeating: 0, count: Self.size / 2)
        var all = [Float](repeating: 0, count: Self.size / 2)
        real.withUnsafeMutableBufferPointer { realPointer in
            imaginary.withUnsafeMutableBufferPointer { imaginaryPointer in
                var split = DSPSplitComplex(realp: realPointer.baseAddress!, imagp: imaginaryPointer.baseAddress!)
                frame.withUnsafeBufferPointer { pointer in
                    pointer.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: Self.size / 2) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(Self.size / 2))
                    }
                }
                fft.forward(input: split, output: &split)
                vDSP.absolute(split, result: &all)
            }
        }
        return Array(all[1...bins])
    }

    /// Zusammendrücken wie das Ohr: leise Töne zählen mit, laute dominieren nicht
    static func compress(_ magnitude: Float) -> Float {
        log(1 + 100 * magnitude)
    }

    /// Ungefähre Lautstärke in dBFS aus der Energie der Beträge
    func decibels(energy: Float) -> Float {
        // Ein Sinus mit voller Lautstärke ergibt im Hann-Fenster einen Betrag von etwa size / 2
        10 * log10(energy / pow(Float(Self.size) / 2, 2) + 1e-12)
    }
}
