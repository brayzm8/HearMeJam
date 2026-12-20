import Foundation

/// Erkennt Tempo und Takt in einer Aufnahme – wie „Detect Tempo“ in FL Studio: erst ein Stück
/// aufnehmen, dann am Stück auswerten. Das ist viel verlässlicher, als Anschlag für Anschlag
/// mitzuzählen, weil alle Anschläge der Aufnahme gemeinsam abstimmen.
///
/// 1. **Kurve:** Alle 10 ms, wie viel lauter die Tonhöhen gerade werden (wie beim OnsetDetector).
///    Jeder Anschlag ist eine Spitze, Abschläge sind höher als Aufschläge.
/// 2. **Tempo:** Die Kurve wird gegen sich selbst verschoben (Autokorrelation). Beim richtigen
///    Schlag-Abstand passen nicht nur die Schläge aufeinander, sondern auch zwei Schläge und ein
///    ganzer Takt. Das entscheidet zwischen Tempi, zu denen ein Muster beide passt
///    (ab, ab-auf, auf-ab-auf passt zu 111 und zu 74 BPM).
/// 3. **Raster:** Dann wird ein gleichmäßiges Raster aus Schlägen so über die Kurve gelegt, dass die
///    Schläge auf möglichst hohen Spitzen liegen – Tempo und Lage werden dabei fein nachgestellt.
///    Das Ende der Aufnahme zählt mehr, denn von dort aus spielt das Schlagzeug weiter.
/// 4. **Die „1“** ist der Schlag am ersten Anschlag: Wer anfängt zu spielen, fängt fast immer auf der 1 an.
enum TempoDetector {
    struct Result {
        /// Der Takt; die „1“ am ersten Anschlag ist Schlag 0
        let beat: Beat
        /// So viel höher liegen die Schläge auf der Kurve als der Durchschnitt (1 = gar nicht)
        let clarity: Double
        /// Die nächstbesten Tempi mit ihrer Wertung (für das Protokoll)
        let candidates: [(bpm: Double, score: Double)]
    }

    /// Tempo, das in Frage kommt (dafür gibt es ½ / ×2, falls es doch doppelt oder halb so schnell ist)
    static let tempoRange = 60.0...160.0
    /// Die meisten Songs zum Schrammeln liegen um dieses Tempo; passen zwei Tempi gleich gut, gewinnt das nähere
    private static let usualBPM = 105.0
    /// Kurvenpunkte pro Sekunde
    private static let framesPerSecond = 100.0

    /// Tempo und Takt aus `samples` (Beginn bei `startTime`). `strums` sind die Anschläge darin
    /// (siehe OnsetDetector), `firstStrum` ist der erste Anschlag überhaupt.
    /// nil, wenn sich kein Takt finden lässt (zu kurz, zu wenig gespielt).
    static func analyze(_ samples: [Float], sampleRate: Double, startTime: Double, strums: [Double],
                        firstStrum: Double) -> Result? {
        let hop = max(64, Int(sampleRate / framesPerSecond))
        let frameDuration = Double(hop) / sampleRate
        let curve = flux(samples, sampleRate: sampleRate, hop: hop)
        guard curve.count >= Int(4 / frameDuration) else { return nil }

        let candidates = tempi(of: curve, frameDuration: frameDuration)
        guard let lag = candidates.first.map({ 60 / $0.bpm / frameDuration }),
              let grid = grid(on: curve, around: lag) else { return nil }

        // Zeit eines Kurvenpunkts: Mitte seines Fensters, wie beim OnsetDetector
        let firstFrame = startTime + Double(Spectrum.size / 2) / sampleRate + OnsetDetector.timingOffset
        var period = grid.lag * frameDuration
        var anchor = firstFrame + grid.phase * frameDuration
        // Feinschliff mit den Anschlägen (genauer als die Kurve in 10-ms-Schritten): Eine Gerade durch
        // die Anschläge nahe an einem Schlag ergibt das genaue Tempo und wo die Schläge liegen
        let onBeat = strums.compactMap { time -> (number: Double, time: Double)? in
            let position = (time - anchor) / period
            return abs(position - position.rounded()) < 0.1 ? (position.rounded(), time) : nil
        }
        if onBeat.count >= 6, let line = line(through: onBeat), abs(line.period / period - 1) < 0.02 {
            period = line.period
            anchor = line.start
        }

        // Der Schlag am ersten Anschlag ist die „1“ (Schlag 0); verankert am letzten Schlag der Aufnahme
        let end = firstFrame + Double(curve.count - 1) * frameDuration
        let downbeat = ((firstStrum - anchor) / period).rounded()
        let last = ((end - anchor) / period).rounded(.down)
        let beat = Beat(time: anchor + last * period, number: Int(last - downbeat), period: period)
        return Result(beat: beat, clarity: grid.clarity, candidates: Array(candidates.prefix(3)))
    }

    /// Ausgleichsgerade: Schlag k liegt bei `start + k · period`
    private static func line(through points: [(number: Double, time: Double)]) -> (start: Double, period: Double)? {
        let meanNumber = points.map(\.number).reduce(0, +) / Double(points.count)
        let meanTime = points.map(\.time).reduce(0, +) / Double(points.count)
        let variance = points.map { pow($0.number - meanNumber, 2) }.reduce(0, +)
        guard variance > 0 else { return nil }
        let period = points.map { ($0.number - meanNumber) * ($0.time - meanTime) }.reduce(0, +) / variance
        return (meanTime - period * meanNumber, period)
    }

    /// Spektraler Fluss je Fenster: Summe, um wie viel die Tonhöhen lauter geworden sind
    private static func flux(_ samples: [Float], sampleRate: Double, hop: Int) -> [Double] {
        let spectrum = Spectrum(sampleRate: sampleRate)
        var previous: [Float]?
        var curve: [Double] = []
        samples.withUnsafeBufferPointer { all in
            var position = 0
            while position + Spectrum.size <= all.count {
                let compressed = spectrum.magnitudes(of: UnsafeBufferPointer(rebasing: all[position..<(position + Spectrum.size)]))
                    .map(Spectrum.compress)
                var sum: Float = 0
                if let previous {
                    for bin in compressed.indices { sum += max(0, compressed[bin] - previous[bin]) }
                }
                curve.append(Double(sum))
                previous = compressed
                position += hop
            }
        }
        return curve
    }

    /// Tempi in BPM, das passendste zuerst (je eins pro Gipfel der Wertung)
    private static func tempi(of curve: [Double], frameDuration: Double) -> [(bpm: Double, score: Double)] {
        let slowest = 60 / tempoRange.lowerBound / frameDuration
        let correlation = autocorrelation(curve, maxLag: min(curve.count * 2 / 3, Int(4.2 * slowest)))
        // Menschen spielen nicht exakt: der höchste Wert bis `tolerance` Punkte daneben zählt
        func fit(_ lag: Double, tolerance: Double) -> Double {
            let low = max(1, Int((lag - tolerance).rounded(.down))), high = Int((lag + tolerance).rounded(.up))
            guard low <= high, high < correlation.count else { return 0 }
            return correlation[low...high].max() ?? 0
        }

        let scores = stride(from: tempoRange.lowerBound, through: tempoRange.upperBound, by: 0.5).map { bpm in
            let lag = 60 / bpm / frameDuration
            // Ein Schlag, zwei Schläge und ein ganzer Takt Abstand – je bis 3 % eines Schlags daneben
            let tolerance = 0.03 * lag
            let bar = fit(4 * lag, tolerance: tolerance)
            let score = fit(lag, tolerance: tolerance) + 0.5 * fit(2 * lag, tolerance: tolerance) + 0.5 * bar
            return (bpm: bpm, score: score * exp(-0.5 * pow(log2(bpm / usualBPM), 2)), bar: bar)
        }
        let peaks = scores.indices.filter { index in
            scores[index].score > 0
                && (index == 0 || scores[index].score > scores[index - 1].score)
                && (index == scores.count - 1 || scores[index].score >= scores[index + 1].score)
        }
        var ranked = peaks.map { scores[$0] }.sorted { $0.score > $1.score }
        // Gegenprobe 3 : 2. Ein Muster wie ab, ab-auf, auf-ab-auf passt auch zu einem um die Hälfte
        // schnelleren oder langsameren Tempo – aber nur beim richtigen wiederholt es sich nach einem
        // Takt. Mit ½ / ×2 ließe sich das nicht korrigieren.
        if let best = ranked.first, let sibling = ranked.first(where: { candidate in
            [1.5, 2.0 / 3].contains { abs(candidate.bpm / best.bpm / $0 - 1) < 0.06 }
                && candidate.score >= 0.75 * best.score && candidate.bar > best.bar + 0.15
        }) {
            ranked.removeAll { $0.bpm == sibling.bpm }
            ranked.insert(sibling, at: 0)
        }
        return ranked.map { (bpm: $0.bpm, score: $0.score) }
    }

    /// Wie gut die Kurve zu sich selbst passt, wenn sie um `lag` Punkte verschoben wird (1 = genau)
    private static func autocorrelation(_ curve: [Double], maxLag: Int) -> [Double] {
        let mean = curve.reduce(0, +) / Double(curve.count)
        let centered = curve.map { $0 - mean }
        let energy = centered.map { $0 * $0 }.reduce(0, +) / Double(centered.count)
        guard energy > 0, maxLag < centered.count else { return [] }
        return (0...maxLag).map { lag in
            var sum = 0.0
            for index in 0..<(centered.count - lag) { sum += centered[index] * centered[index + lag] }
            return sum / Double(centered.count - lag) / energy
        }
    }

    /// Das gleichmäßige Raster (Abstand und Lage des ersten Schlags, in Kurvenpunkten), dessen Schläge
    /// auf den höchsten Spitzen liegen. Gesucht wird bis 4 % um `lag`; spätere Schläge zählen mehr.
    private static func grid(on curve: [Double], around lag: Double) -> (lag: Double, phase: Double, clarity: Double)? {
        // Spitzen verbreitern: Anschläge wackeln um ein paar Dutzend Millisekunden
        let width = max(2, lag / 24)
        let reach = Int((3 * width).rounded(.up))
        let kernel = (-reach...reach).map { exp(-0.5 * pow(Double($0) / width, 2)) }
        let smooth = curve.indices.map { index in
            (-reach...reach).reduce(0.0) { sum, offset in
                let source = index + offset
                return source >= 0 && source < curve.count ? sum + curve[source] * kernel[offset + reach] : sum
            }
        }
        let average = smooth.reduce(0, +) / Double(smooth.count)
        guard average > 0 else { return nil }

        let end = Double(smooth.count - 1)
        var best: (score: Double, lag: Double, phase: Double)?
        for step in -40...40 {
            let candidate = lag * (1 + Double(step) / 1000)
            for phase in stride(from: 0, to: candidate, by: 0.5) {
                var sum = 0.0, weights = 0.0
                for position in stride(from: phase, to: end, by: candidate) {
                    let index = Int(position), fraction = position - Double(index)
                    let weight = 0.5 + 0.5 * position / end
                    sum += (smooth[index] * (1 - fraction) + smooth[index + 1] * fraction) * weight
                    weights += weight
                }
                let score = sum / max(weights, 1)
                if score > best?.score ?? -1 { best = (score, candidate, phase) }
            }
        }
        return best.map { ($0.lag, $0.phase, $0.score / average) }
    }
}
