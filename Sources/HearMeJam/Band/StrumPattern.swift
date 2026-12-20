import Foundation

/// Das Anschlagsmuster der Gitarre in einem Takt: Wie oft und wie kräftig wird auf jedem der
/// 16 Sechzehntel angeschlagen? Daraus ergibt sich, was die Band dazu spielen kann (siehe Drummer):
/// Viertel, Achtel oder Sechzehntel, gerade oder geswingt, und wo die Betonungen liegen.
struct StrumPattern: Equatable {
    /// Das feinste Raster, in dem gespielt wird
    enum Feel: Equatable {
        case sparse, quarters, eighths, sixteenths
    }

    /// Je Sechzehntel: Anteil der Takte, in denen dort angeschlagen wurde (0…1)
    private(set) var hits = Array(repeating: 0.0, count: 16)
    /// Je Sechzehntel: durchschnittliche Lautstärke der Anschläge dort (1 = der lauteste)
    private(set) var strength = Array(repeating: 0.0, count: 16)
    /// Achtel zwischen den Schlägen kommen eher bei 2/3 als in der Mitte (Shuffle)
    private(set) var swing = false
    /// Über so viele Takte wurde gezählt
    private(set) var bars = 0.0

    init() {}

    /// Muster aus Anschlägen, eingeordnet in den Takt `beat`
    init(onsets: [OnsetDetector.Onset], beat: Beat) {
        let positions = zip(onsets, Self.loudness(onsets)).map { (position: beat.position(at: $0.time), strength: $1) }
        guard let first = positions.first?.position, let last = positions.last?.position else { return }
        bars = max(1, (last - first) / Double(Beat.beatsPerBar))

        // Swing: Wo liegen die Anschläge zwischen zwei Schlägen? Bei 2/3 = Shuffle; in der Mitte
        // (gerade Achtel) oder bei 3/4 (Sechzehntel) nicht
        let between = positions.map { $0.position - $0.position.rounded(.down) }
        let triplets = between.filter { abs($0 - 2.0 / 3) < 0.05 }.count
        let straight = between.filter { abs($0 - 0.5) < 0.06 || abs($0 - 0.75) < 0.05 }.count
        swing = triplets >= 4 && triplets > straight

        var count = Array(repeating: 0.0, count: 16)
        var sum = Array(repeating: 0.0, count: 16)
        for (position, strength) in positions {
            let whole = position.rounded(.down)
            var fraction = position - whole
            if swing, fraction > 0.5, fraction < 0.85 { fraction = 0.5 } // geswingte Achtel zählen als Achtel
            let step = ((Int(whole) * 4 + Int((fraction * 4).rounded())) % 16 + 16) % 16
            count[step] += 1
            sum[step] += strength
        }
        for step in 0..<16 {
            hits[step] = min(1, count[step] / bars)
            strength[step] = count[step] > 0 ? sum[step] / count[step] : 0
        }
    }

    /// Schritte, auf denen in mindestens der Hälfte der Takte angeschlagen wurde
    var played: [Int] {
        (0..<16).filter { hits[$0] >= 0.5 }
    }

    var feel: Feel {
        let played = played
        // Sechzehntel erst, wenn sie einen guten Teil ausmachen – ein paar verspätete Aufschläge
        // (z. B. bei 2,65 statt 2,5) sind noch keine Sechzehntel
        let total = hits.reduce(0, +)
        let odd = (0..<16).filter { $0 % 2 == 1 }.map { hits[$0] }.reduce(0, +)
        if odd >= max(1, 0.25 * total) { return .sixteenths }
        if played.contains(where: { $0 % 4 == 2 }) { return .eighths }
        return played.count >= 3 ? .quarters : .sparse
    }

    /// Raster des Musters in Teilen je Schlag: 2 = Achtel, 3 = Triolen (Shuffle), 4 = Sechzehntel
    var subdivision: Int {
        if swing { return 3 }
        return feel == .sixteenths ? 4 : 2
    }

    /// Lautstärke jedes Anschlags im Verhältnis zum lautesten (1 = der lauteste, 0,5 = 6 dB leiser)
    private static func loudness(_ onsets: [OnsetDetector.Onset]) -> [Double] {
        let loudest = onsets.map(\.level).max() ?? 0
        return onsets.map { Double(pow(10, ($0.level - loudest) / 20)) }
    }

    /// Betonte Schritte: deutlich kräftiger angeschlagen als der Durchschnitt
    var accents: [Int] {
        let played = played
        guard !played.isEmpty else { return [] }
        let mean = played.map { strength[$0] }.reduce(0, +) / Double(played.count)
        return played.filter { strength[$0] >= mean * 1.15 }
    }
}
