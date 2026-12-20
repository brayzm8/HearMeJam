import Foundation

/// Tonleitern, in denen Gitarristen denken – vor allem die Pentatonik. Wer ein Solo oder eine Melodie
/// spielt, greift fast immer in einem festen **Kasten**: einer Lage, in der die Tonleiter bequem unter
/// den vier Fingern liegt (bei der Pentatonik zwei Töne pro Saite). Die fünf Kästen der Pentatonik
/// liegen hintereinander über das ganze Griffbrett.
struct Scale: Hashable {
    enum Kind: CaseIterable, Hashable {
        case minorPentatonic, majorPentatonic, blues, minor, major

        var intervals: [Int] {
            switch self {
            case .minorPentatonic: return [0, 3, 5, 7, 10]
            case .majorPentatonic: return [0, 2, 4, 7, 9]
            case .blues: return [0, 3, 5, 6, 7, 10]
            case .minor: return [0, 2, 3, 5, 7, 8, 10]
            case .major: return [0, 2, 4, 5, 7, 9, 11]
            }
        }

        var name: String {
            switch self {
            case .minorPentatonic: return "MOLL-PENTATONIK"
            case .majorPentatonic: return "DUR-PENTATONIK"
            case .blues: return "BLUES"
            case .minor: return "MOLL"
            case .major: return "DUR"
            }
        }
    }

    var root: Int
    var kind: Kind

    var name: String { "\(Guitar.noteNames[root])-\(kind.name)" }
    var pitchClasses: Set<Int> { Set(kind.intervals.map { (root + $0) % 12 }) }

    /// Steht die Tonart in Dur (sonst Moll)?
    var isMajor: Bool { kind == .majorPentatonic || kind == .major }

    /// Die Töne der Tonart (für ihre Akkorde): Pentatonik und Blues sind Teile von Dur bzw. Moll. In Moll
    /// gehört auch die große Septime dazu (harmonisch Moll) – daher ist die Dominante in Moll meist Dur (in D-Moll: A).
    var parentClasses: Set<Int> {
        var classes = Set((isMajor ? Kind.major : Kind.minor).intervals.map { (root + $0) % 12 })
        if !isMajor { classes.insert((root + 11) % 12) }
        return classes
    }

    /// Die Pentatonik der Tonart – an ihr hängen die Kästen, in denen Gitarristen greifen
    var pentatonic: Scale {
        Scale(root: root, kind: isMajor ? .majorPentatonic : .minorPentatonic)
    }

    /// Stufe eines Akkords in der Tonart, wie Musiker sie schreiben: I, ii, V7, vi … (Moll klein)
    func degree(of chord: Chord) -> String {
        let names = ["I", "bII", "II", "bIII", "III", "IV", "#IV", "V", "bVI", "VI", "bVII", "VII"]
        let numeral = names[(chord.root - root + 12) % 12]
        switch chord.quality {
        case .minor: return numeral.lowercased()
        case .minor7: return numeral.lowercased() + "7"
        case .major: return numeral
        case .dominant7: return numeral + "7"
        case .major7: return numeral + "maj7"
        case .sus2: return numeral + "sus2"
        case .sus4: return numeral + "sus4"
        case .power: return numeral + "5"
        }
    }

    /// Wie gut die Hand in Lage `hand` (Zeigefinger an diesem Bund, Finger bis hand + 3) einen Kasten
    /// der Pentatonik greift: Anzahl ihrer Töne unter den vier Fingern über alle Saiten. In den fünf
    /// Kästen sind es zwei pro Saite (12), dazwischen weniger.
    func notesUnderHand(at hand: Int) -> Int {
        let classes = pentatonic.pitchClasses
        var count = 0
        for open in Guitar.openStrings {
            for fret in hand...(hand + 3) where classes.contains((open + fret) % 12) { count += 1 }
        }
        return count
    }

    /// Ist der Ton (Saite, Bund) Teil des Kastens in Lage `hand`?
    func isInBox(string: Int, fret: Int, hand: Int) -> Bool {
        guard pentatonic.pitchClasses.contains(Guitar.pitch(string: string, fret: fret) % 12) else { return false }
        return (hand...(hand + 3)).contains(fret)
    }

    // MARK: Erkennen

    /// Die Tonleiter, die am besten zu den Tönen passt: möglichst viel von dem, was klingt, liegt darin;
    /// kleinere Tonleitern (Pentatonik) gewinnen, wenn sie fast genauso gut passen; der Grundton klingt oft.
    static func best(for notes: [Note], from start: Double = -.infinity, to end: Double = .infinity) -> (scale: Scale, fit: Double)? {
        var weights = [Double](repeating: 0, count: 12)
        for note in notes where note.end > start && note.start < end {
            let length = min(note.end, end) - max(note.start, start)
            weights[note.pitch % 12] += Double(note.amplitude) * min(1, max(0, length))
        }
        let total = weights.reduce(0, +)
        guard total > 0, let strongest = weights.max() else { return nil }
        var best: (scale: Scale, fit: Double, score: Double)?
        for root in 0..<12 {
            for kind in Kind.allCases {
                let scale = Scale(root: root, kind: kind)
                let inside = scale.pitchClasses.map { weights[$0] }.reduce(0, +) / total
                let score = inside - 0.035 * Double(kind.intervals.count - 5) + 0.08 * weights[root] / strongest
                if score > best?.score ?? -1 { best = (scale, inside, score) }
            }
        }
        return best.map { ($0.scale, $0.fit) }
    }

    /// Tonleiter je Abschnitt: im ganzen Stück die eine, die am besten passt; wechselt nur, wenn ein
    /// Abschnitt (16 Sekunden) deutlich besser zu einer anderen passt (z. B. ein Solo in anderer Tonart)
    static func sections(of notes: [Note], duration: Double) -> [(start: Double, end: Double, scale: Scale)] {
        guard let overall = best(for: notes) else { return [] }
        var result: [(start: Double, end: Double, scale: Scale)] = []
        for start in stride(from: 0.0, to: max(duration, 1), by: 8) {
            let end = start + 16
            var scale = overall.scale
            if let local = best(for: notes, from: start, to: end) {
                let overallHere = fit(of: overall.scale, notes: notes, from: start, to: end)
                if local.fit > overallHere + 0.08 { scale = local.scale }
            }
            let section = (start: start, end: min(duration, start + 8), scale: scale)
            if let last = result.last, last.scale == scale {
                result[result.count - 1].end = section.end
            } else {
                result.append(section)
            }
        }
        return result
    }

    private static func fit(of scale: Scale, notes: [Note], from start: Double, to end: Double) -> Double {
        var inside = 0.0, total = 0.0
        let classes = scale.pitchClasses
        for note in notes where note.end > start && note.start < end {
            let weight = Double(note.amplitude) * min(1, max(0, min(note.end, end) - max(note.start, start)))
            total += weight
            if classes.contains(note.pitch % 12) { inside += weight }
        }
        return total > 0 ? inside / total : 0
    }
}
