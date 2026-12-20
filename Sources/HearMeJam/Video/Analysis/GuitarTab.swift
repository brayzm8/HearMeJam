import Foundation

/// Die Gitarre: Standardstimmung, Saite 0 ist das tiefe E
enum Guitar {
    /// MIDI-Tonhöhe der leeren Saiten: E A D G B E
    static let openStrings = [40, 45, 50, 55, 59, 64]
    static let stringNames = ["E", "A", "D", "G", "B", "E"]
    /// So viele Bünde zeigt das Griffbrett
    static let frets = 20
    /// Diese Töne kann eine Gitarre spielen
    static let range = openStrings[0]...(openStrings[5] + frets)

    static let noteNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

    /// Tonhöhe auf Saite `string` im Bund `fret`
    static func pitch(string: Int, fret: Int) -> Int { openStrings[string] + fret }
}

/// Ein Akkord: Grundton (0 = C … 11 = B) und Art
struct Chord: Hashable {
    enum Quality: CaseIterable {
        case major, minor, dominant7, major7, minor7, sus2, sus4, power

        /// Abstände der Akkordtöne zum Grundton in Halbtönen
        var intervals: [Int] {
            switch self {
            case .major: return [0, 4, 7]
            case .minor: return [0, 3, 7]
            case .dominant7: return [0, 4, 7, 10]
            case .major7: return [0, 4, 7, 11]
            case .minor7: return [0, 3, 7, 10]
            case .sus2: return [0, 2, 7]
            case .sus4: return [0, 5, 7]
            case .power: return [0, 7]
            }
        }

        var suffix: String {
            switch self {
            case .major: return ""
            case .minor: return "m"
            case .dominant7: return "7"
            case .major7: return "maj7"
            case .minor7: return "m7"
            case .sus2: return "sus2"
            case .sus4: return "sus4"
            case .power: return "5"
            }
        }

        /// Einfache Dur- und Moll-Akkorde gewinnen, wenn ein Zusatzton nur leise mitklingt
        var preference: Double {
            switch self {
            case .major, .minor: return 1
            case .dominant7, .minor7: return 0.96
            case .major7: return 0.95
            case .sus2, .sus4: return 0.93
            case .power: return 0.9
            }
        }
    }

    var root: Int
    var quality: Quality

    var name: String { Guitar.noteNames[root] + quality.suffix }
    var pitchClasses: [Int] { quality.intervals.map { (root + $0) % 12 } }
}

/// Ein Griff: für jede Saite der Bund (0 = leer) oder nil (nicht gespielt)
struct Voicing: Hashable {
    var chord: Chord
    var frets: [Int?]

    var pitches: [Int] {
        frets.enumerated().compactMap { string, fret in fret.map { Guitar.pitch(string: string, fret: $0) } }
    }

    /// Wo die Hand ungefähr liegt (Durchschnitt der gegriffenen Bünde; 0 bei offenen Griffen)
    var handPosition: Double {
        let fretted = frets.compactMap { $0 }.filter { $0 > 0 }
        guard let lowest = fretted.min() else { return 0 }
        return frets.contains(0) ? 0 : Double(lowest + (fretted.max() ?? lowest)) / 2
    }

    // MARK: Griff-Bibliothek

    /// Verschiebbare Griffe (Barré) über die ganze Gitarre, dazu die offenen Griffe aus der ersten Lage
    static let library: [Voicing] = {
        typealias Shape = (rootString: Int, shapes: [(Chord.Quality, [Int?])])
        let movable: [Shape] = [
            // E-Form: Grundton auf der tiefen E-Saite (leer = E-Dur, im 1. Bund = F-Dur …)
            (0, [(.major, [0, 2, 2, 1, 0, 0]), (.minor, [0, 2, 2, 0, 0, 0]), (.dominant7, [0, 2, 0, 1, 0, 0]),
                 (.minor7, [0, 2, 0, 0, 0, 0]), (.major7, [0, 2, 1, 1, 0, 0]), (.sus4, [0, 2, 2, 2, 0, 0]),
                 (.power, [0, 2, 2, nil, nil, nil])]),
            // A-Form: Grundton auf der A-Saite
            (1, [(.major, [nil, 0, 2, 2, 2, 0]), (.minor, [nil, 0, 2, 2, 1, 0]), (.dominant7, [nil, 0, 2, 0, 2, 0]),
                 (.minor7, [nil, 0, 2, 0, 1, 0]), (.major7, [nil, 0, 2, 1, 2, 0]), (.sus2, [nil, 0, 2, 2, 0, 0]),
                 (.sus4, [nil, 0, 2, 2, 3, 0]), (.power, [nil, 0, 2, 2, nil, nil])]),
            // D-Form: Grundton auf der D-Saite
            (2, [(.major, [nil, nil, 0, 2, 3, 2]), (.minor, [nil, nil, 0, 2, 3, 1]), (.dominant7, [nil, nil, 0, 2, 1, 2]),
                 (.minor7, [nil, nil, 0, 2, 1, 1]), (.major7, [nil, nil, 0, 2, 2, 2]), (.sus2, [nil, nil, 0, 2, 3, 0]),
                 (.sus4, [nil, nil, 0, 2, 3, 3])]),
        ]
        var result: [Voicing] = []
        for (rootString, shapes) in movable {
            for (quality, shape) in shapes {
                for offset in 0...15 {
                    let frets = shape.map { $0.map { $0 + offset } }
                    guard frets.compactMap({ $0 }).allSatisfy({ $0 <= Guitar.frets }) else { continue }
                    let root = (Guitar.openStrings[rootString] + offset) % 12
                    result.append(Voicing(chord: Chord(root: root, quality: quality), frets: frets))
                }
            }
        }
        // Offene Griffe, die keine verschobene Form sind
        let open: [(Int, Chord.Quality, [Int?])] = [
            (0, .major, [nil, 3, 2, 0, 1, 0]), (0, .dominant7, [nil, 3, 2, 3, 1, 0]), (0, .major7, [nil, 3, 2, 0, 0, 0]),
            (7, .major, [3, 2, 0, 0, 0, 3]), (7, .major, [3, 2, 0, 0, 3, 3]), (7, .dominant7, [3, 2, 0, 0, 0, 1]),
            (7, .major7, [3, 2, 0, 0, 0, 2]),
            (11, .dominant7, [nil, 2, 1, 2, 0, 2]),
            (5, .major7, [nil, nil, 3, 2, 1, 0]),
        ]
        result += open.map { Voicing(chord: Chord(root: $0.0, quality: $0.1), frets: $0.2) }
        return result
    }()
}

/// Das Ergebnis der Analyse: welcher Ton wo auf dem Griffbrett gespielt wird und welche Akkorde wann klingen
struct GuitarTab {
    struct PlacedNote {
        var note: Note
        var string: Int
        var fret: Int
        /// Bend, Slide, Hammer-on, Pull-off (siehe Techniques.swift)
        var technique: Technique? = nil
        /// Bei Legato: Bund des Tons, von dem aus gespielt wird (gleiche Saite)
        var fromFret: Int? = nil
    }

    struct ChordSpan {
        var start: Double
        var end: Double
        var voicing: Voicing
        var style: Style = .strummed
        /// Zeitpunkte der einzelnen Schläge, wenn geschlagen wird
        var strums: [Double] = []
        var chord: Chord { voicing.chord }
    }

    var notes: [PlacedNote]
    var chords: [ChordSpan]
    /// Tonleiter je Abschnitt (siehe Scale)
    var scales: [(start: Double, end: Double, scale: Scale)] = []
    /// Lage der Hand über die Zeit (Zeigefinger an diesem Bund)
    var hands: [(time: Double, fret: Int)] = []

    /// Tonleiter zur Zeit `time`
    func scale(at time: Double) -> Scale? {
        scales.first { $0.start <= time && time < $0.end }?.scale ?? scales.last?.scale
    }

    /// Der Griff, der zur Zeit `time` zu sehen sein soll: der des Akkords – aber dort am Hals, wo die Hand
    /// gerade ist (ein Abschnitt kann in einer Lage beginnen und in einer anderen weitergehen)
    func voicing(of span: ChordSpan, at time: Double) -> Voicing {
        guard let hand = hand(at: time) else { return span.voicing }
        func position(_ voicing: Voicing) -> Double {
            let fretted = voicing.frets.compactMap { $0 }.filter { $0 > 0 }
            return Double(fretted.min() ?? 1)
        }
        if abs(position(span.voicing) - Double(hand)) <= 3 { return span.voicing }
        let sounding = notes(at: time)
        func score(_ voicing: Voicing) -> Double {
            let hits = sounding.filter { voicing.frets[$0.string] == $0.fret }.count
            return Double(hits) - 0.3 * abs(position(voicing) - Double(hand))
        }
        return Voicing.library.filter { $0.chord == span.chord }.max { score($0) < score($1) } ?? span.voicing
    }

    /// Lage der Hand zur Zeit `time` (die zuletzt gewählte)
    func hand(at time: Double) -> Int? {
        hands.last { $0.time <= time + 0.02 }?.fret ?? hands.first?.fret
    }

    /// Akkord zur Zeit `time`
    func chordIndex(at time: Double) -> Int? {
        chords.firstIndex { $0.start <= time && time < $0.end }
    }

    /// Nächster Akkord nach `time` (mit einem anderen Namen als der aktuelle)
    func nextChord(after time: Double) -> ChordSpan? {
        let current = chordIndex(at: time).map { chords[$0].chord }
        return chords.first { $0.start > time && $0.chord != current }
    }

    /// Töne, die zur Zeit `time` klingen
    func notes(at time: Double) -> [PlacedNote] {
        notes.filter { $0.note.start <= time && time < $0.note.end }
    }

    // MARK: Aus Tönen eine Tabulatur machen

    /// Abstand der Zeitpunkte, an denen der Akkord bestimmt wird
    private static let step = 0.1

    static func arrange(_ allNotes: [Note], duration: Double) -> GuitarTab {
        let joined = joinFragments(allNotes.filter { Guitar.range.contains($0.pitch) })
        let found = techniques(of: joined)
        let clean = droppingGhosts(found.notes, techniques: found.techniques, legatoFrom: found.legatoFrom)
        // Musiktheorie: Tonleiter je Abschnitt; schwache, kurze Töne außerhalb sind fast immer Fehlerkennungen
        let scales = Scale.sections(of: clean.notes, duration: duration)
        func scale(at time: Double) -> Scale? { scales.first { $0.start <= time && time < $0.end }?.scale ?? scales.last?.scale }
        let (notes, techniques, legato) = keeping(clean) { note, technique in
            guard technique == nil, let scale = scale(at: note.start), !scale.pitchClasses.contains(note.pitch % 12) else { return true }
            return note.amplitude >= 0.5 || note.end - note.start >= 0.2
        }
        let chords = voicings(for: segments(of: notes, duration: duration, scale: scale), notes: notes)
        let (placed, hands) = place(notes, techniques: techniques, legatoFrom: legato, chords: chords, scale: scale)
        let matched = matchingVoicings(chords, notes: placed, hands: hands)
        return GuitarTab(notes: placed, chords: styles(of: matched, notes: placed), scales: scales, hands: hands)
    }

    /// Erst wenn feststeht, wo die Hand ist, ist klar, welcher Griff gemeint ist: je Akkord der Griff, in
    /// dem die gespielten Töne liegen und der zur Lage der Hand passt (statt z. B. Bb im 1. Bund anzuzeigen,
    /// während die Töne im 13. gespielt werden)
    private static func matchingVoicings(_ chords: [ChordSpan], notes: [PlacedNote], hands: [(time: Double, fret: Int)]) -> [ChordSpan] {
        chords.map { span in
            let inside = notes.filter { $0.note.start >= span.start - 0.02 && $0.note.start < span.end }
            let handFrets = hands.filter { $0.time >= span.start - 0.02 && $0.time < span.end }.map { Double($0.fret) }
            guard !inside.isEmpty, !handFrets.isEmpty else { return span }
            let hand = handFrets.reduce(0, +) / Double(handFrets.count)
            func score(_ voicing: Voicing) -> Double {
                let hits = inside.filter { voicing.frets[$0.string] == $0.fret }.count
                let fretted = voicing.frets.compactMap { $0 }.filter { $0 > 0 }
                let center = fretted.isEmpty ? 1 : Double(fretted.min()!)
                return Double(hits) / Double(inside.count) - 0.08 * abs(center - hand)
            }
            var span = span
            if let best = Voicing.library.filter({ $0.chord == span.chord }).max(by: { score($0) < score($1) }),
               score(best) > score(span.voicing) {
                span.voicing = best
            }
            return span
        }
    }

    /// Nur die Töne behalten, für die `keep` gilt; Technik und Legato-Verweise wandern mit
    static func keeping(_ input: (notes: [Note], techniques: [Technique?], legatoFrom: [Int?]),
                        where keep: (Note, Technique?) -> Bool) -> (notes: [Note], techniques: [Technique?], legatoFrom: [Int?]) {
        let isSource = Set(input.legatoFrom.compactMap { $0 })
        let kept = input.notes.indices.filter { isSource.contains($0) || keep(input.notes[$0], input.techniques[$0]) }
        var newIndex = [Int?](repeating: nil, count: input.notes.count)
        for (position, index) in kept.enumerated() { newIndex[index] = position }
        return (kept.map { input.notes[$0] }, kept.map { input.techniques[$0] },
                kept.map { input.legatoFrom[$0].flatMap { newIndex[$0] } })
    }

    /// Die Erkennung zerhackt lang klingende Töne oft in mehrere Stücke (beim Vibrato, beim Leiserwerden).
    /// Gleiche Tonhöhe, direkt anschließend und ohne neuen Anschlag: das ist ein einziger Ton.
    static func joinFragments(_ input: [Note]) -> [Note] {
        var result: [Note] = []
        /// Wo der letzte Ton jeder Tonhöhe in `result` steht
        var latest: [Int: Int] = [:]
        for note in input.sorted(by: { $0.start < $1.start }) {
            if let index = latest[note.pitch], note.attack < pickAttack,
               note.start - result[index].end < 0.08, note.start > result[index].start {
                var joined = result[index]
                let gap = max(0, Int(((note.start - joined.end) * 86).rounded()))
                joined.bend += [Float](repeating: joined.bend.last ?? 0, count: gap) + note.bend
                let first = Float(joined.end - joined.start), second = Float(note.end - note.start)
                joined.amplitude = (joined.amplitude * first + note.amplitude * second) / max(0.001, first + second)
                joined.end = max(joined.end, note.end)
                result[index] = joined
            } else {
                latest[note.pitch] = result.count
                result.append(note)
            }
        }
        return result
    }

    /// Welche Tonklassen (C, C#, …) wie stark klingen. Frisch angeschlagene Töne zählen mehr.
    private static func chroma(at time: Double, of notes: [Note]) -> (energy: [Double], bass: Int?) {
        var energy = [Double](repeating: 0, count: 12)
        var lowest: Int?
        for note in notes where note.start <= time + 0.05 && note.end > time {
            let age = max(0, time - note.start)
            energy[note.pitch % 12] += Double(note.amplitude) * exp(-age / 2)
            if note.pitch < lowest ?? Int.max { lowest = note.pitch }
        }
        return (energy, lowest.map { $0 % 12 })
    }

    /// Akkordfolge: alle 0,1 s jeden Akkord bewerten, dann den Weg mit der besten Gesamtwertung wählen.
    /// Ein Wechsel kostet etwas, damit kurze Zwischentöne den Akkord nicht dauernd umspringen lassen.
    private static func segments(of notes: [Note], duration: Double, scale: (Double) -> Scale?) -> [(start: Double, end: Double, chord: Chord)] {
        let chords = (0..<12).flatMap { root in Chord.Quality.allCases.map { Chord(root: root, quality: $0) } }
        let count = Int(duration / step) + 1
        guard count > 1, !notes.isEmpty else { return [] }

        // Wertung je Zeitpunkt: Index chords.count = „kein Akkord“
        let noChord = chords.count
        var scores: [[Double]] = []
        for index in 0..<count {
            let time = Double(index) * step
            let (energy, bass) = chroma(at: time, of: notes)
            // Akkorde der Tonart (alle Töne in ihrer Tonleiter) sind viel wahrscheinlicher als fremde
            let key = scale(time)?.parentClasses
            let strongest = energy.max() ?? 0
            let significant = energy.filter { $0 > 0.2 * strongest }.count
            let length = sqrt(energy.map { $0 * $0 }.reduce(0, +))
            var row = chords.map { chord -> Double in
                guard strongest > 0, significant >= 2 else { return 0 }
                if significant == 2 && chord.quality != .power { return 0 }
                let tones = chord.pitchClasses
                let dot = tones.enumerated().reduce(0.0) { sum, item in sum + energy[item.element] * (item.offset == 0 ? 1.2 : 1) }
                let templateLength = sqrt(1.44 + Double(tones.count - 1))
                var score = dot / (length * templateLength) * chord.quality.preference
                if bass == chord.root { score *= 1.1 }
                if let key { score *= Set(chord.pitchClasses).isSubset(of: key) ? 1.04 : 0.96 }
                return score
            }
            row.append(0.55)
            scores.append(row)
        }

        // Bester Weg (Viterbi): bleiben kostet nichts, wechseln `change`
        let change = 0.35
        var total = scores[0]
        var back: [[Int]] = []
        for index in 1..<count {
            let bestIndex = total.indices.max { total[$0] < total[$1] }!
            var next = total, from = [Int](repeating: 0, count: total.count)
            for state in total.indices {
                let switched = total[bestIndex] - change
                if total[state] >= switched {
                    next[state] = total[state] + scores[index][state]; from[state] = state
                } else {
                    next[state] = switched + scores[index][state]; from[state] = bestIndex
                }
            }
            total = next
            back.append(from)
        }
        var state = total.indices.max { total[$0] < total[$1] }!
        var path = [state]
        for from in back.reversed() { state = from[state]; path.append(state) }
        path.reverse()

        // Abschnitte gleicher Akkorde; „kein Akkord“ als nil. `searchFrom`: ab hier wird der Anschlag gesucht.
        typealias Run = (start: Double, end: Double, chord: Chord?, searchFrom: Double)
        var runs: [Run] = []
        var runStart = 0
        for index in 1...count where index == count || path[index] != path[runStart] {
            let start = Double(runStart) * step
            runs.append((start, Double(index) * step, path[runStart] == noChord ? nil : chords[path[runStart]], start - 0.35))
            runStart = index
        }

        var merged: [Run] = []
        for run in runs {
            guard let last = merged.last else { merged.append(run); continue }
            // Ein Akkord, dessen Töne alle schon im vorigen stecken (F → F5), ist nur dessen Ausklingen
            let isFading = last.chord.map { previous in
                run.chord.map { Set($0.pitchClasses).isSubset(of: Set(previous.pitchClasses)) } ?? false
            } ?? false
            if last.chord == run.chord || isFading || run.end - run.start < minimumChordLength {
                // gleicher Akkord, Ausklingen oder kurzer Ausreißer: gehört zum Abschnitt davor
                merged[merged.count - 1].end = run.end
            } else if last.chord == nil, last.end - last.start < maximumHold, merged.count > 1, run.chord != nil {
                // Lücke zwischen zwei Akkorden (nur Melodie oder Bass, oder kurz Stille): Wer Gitarre
                // spielt, hält den Griff, bis der nächste kommt
                merged.removeLast()
                merged[merged.count - 1].end = last.end
                if merged[merged.count - 1].chord == run.chord {
                    merged[merged.count - 1].end = run.end
                } else {
                    merged.append((run.start, run.end, run.chord, max(last.start - 0.3, run.start - 1)))
                }
            } else {
                merged.append(run)
            }
        }

        // Der Wechsel liegt genau auf dem Anschlag des neuen Akkords (die Bewertung hinkt wegen des
        // Nachklangs etwas hinterher). Gesucht werden nur Töne, die neu dazukommen.
        for index in merged.indices.dropFirst() {
            guard let chord = merged[index].chord else { continue }
            var tones = Set(chord.pitchClasses)
            let fresh = tones.subtracting(merged[index - 1].chord?.pitchClasses ?? [])
            if !fresh.isEmpty { tones = fresh }
            let window = merged[index].searchFrom...(merged[index].start + 0.15)
            if let strum = notes.filter({ tones.contains($0.pitch % 12) && window.contains($0.start) }).map(\.start).min(),
               strum > merged[index - 1].start + 0.1 {
                merged[index - 1].end = strum
                merged[index].start = strum
            }
        }
        return merged.compactMap { run in run.chord.map { (run.start, run.end, $0) } }
    }

    /// So lange wird ein Griff über eine Lücke gehalten (Sekunden)
    private static let maximumHold = 4.0

    /// Kürzer klingt kein Akkord (Sekunden); kürzere Abschnitte werden dem Nachbarn zugeschlagen
    private static let minimumChordLength = 0.4

    /// Für jeden Akkord den Griff, der am besten zu den tatsächlich gehörten Tönen passt –
    /// und nah an der Hand bleibt (niemand springt ohne Grund über das Griffbrett)
    private static func voicings(for segments: [(start: Double, end: Double, chord: Chord)], notes: [Note]) -> [ChordSpan] {
        var hand = 0.0
        return segments.compactMap { segment in
            // Wie stark jede Tonhöhe in diesem Abschnitt klingt
            var heard: [Int: Double] = [:]
            for note in notes where note.start < segment.end && note.end > segment.start {
                let overlap = min(note.end, segment.end) - max(note.start, segment.start)
                heard[note.pitch, default: 0] += Double(note.amplitude) * overlap
            }
            let loudest = heard.values.max() ?? 1
            heard = heard.mapValues { $0 / loudest }
            let heardClasses = Set(heard.filter { $0.value > 0.15 }.keys.map { $0 % 12 })
            let chordClasses = Set(segment.chord.pitchClasses)

            let candidates = Voicing.library.filter { $0.chord == segment.chord }
            let best = candidates.max { score($0) < score($1) }
            func score(_ voicing: Voicing) -> Double {
                var score = 0.0
                let pitches = voicing.pitches
                for pitch in pitches {
                    if let weight = heard[pitch] { score += weight }
                    else if heardClasses.contains(pitch % 12) { score -= 0.05 }
                    else { score -= 0.15 }
                }
                for (pitch, weight) in heard where weight > 0.2 && !pitches.contains(pitch) {
                    score -= chordClasses.contains(pitch % 12) ? 0.3 * weight : 0.1 * weight
                }
                score -= 0.04 * abs(voicing.handPosition - hand)
                if voicing.frets.contains(0) { score += 0.05 }
                return score
            }
            guard let best else { return nil }
            hand = best.handPosition
            return ChordSpan(start: segment.start, end: segment.end, voicing: best)
        }
    }

    // MARK: Saite und Bund – so, wie eine Hand es greifen kann

    /// So weit reicht die Hand: Zeigefinger an Bund h, die anderen Finger bis h + 3, gestreckt h + 4
    private static let reach = 4

    /// Jeder Ton bekommt Saite und Bund. Die Hand hat eine **Lage** (Zeigefinger an Bund h); alle Töne,
    /// die zusammen einsetzen, müssen in diese Lage passen (leere Saiten gehen immer) und auf
    /// verschiedenen Saiten liegen. Gesucht wird die Folge von Lagen über das ganze Stück, bei der die
    /// Töne am bequemsten liegen und die Hand am seltensten springt (Viterbi, wie bei den Akkorden).
    /// Liegt ein Ton im aktuellen Akkordgriff, wird er bevorzugt dort gegriffen. Töne, die in der
    /// gewählten Lage nicht greifbar sind, gehören fast immer nicht dazu (Obertöne, andere
    /// Instrumente) und fallen weg.
    private static func place(_ input: [Note], techniques: [Technique?], legatoFrom: [Int?],
                              chords: [ChordSpan], scale: (Double) -> Scale?) -> (notes: [PlacedNote], hands: [(time: Double, fret: Int)]) {
        // Ohne Akkord (Melodie): ein Ton genau eine Oktave (oder Oktave + Quinte) über einem gleichzeitig
        // angeschlagenen, lauteren Ton ist dessen Oberton
        let isOvertone = input.indices.map { index -> Bool in
            let note = input[index]
            guard techniques[index] == nil,
                  !chords.contains(where: { $0.start <= note.start + 0.05 && note.start < $0.end }) else { return false }
            return input.contains { other in
                [12, 19, 24].contains(note.pitch - other.pitch) && abs(other.start - note.start) < 0.06
                    && other.amplitude >= note.amplitude
            }
        }

        // Gruppen: Töne, die zusammen einsetzen (höchstens sechs, die lautesten – mehr Saiten gibt es nicht)
        var groups: [[Int]] = []
        for index in input.indices where !isOvertone[index] {
            if let first = groups.last?.first, input[index].start - input[first].start < 0.05 {
                groups[groups.count - 1].append(index)
            } else {
                groups.append([index])
            }
        }
        groups = groups.map { group in
            Array(group.sorted { input[$0].amplitude > input[$1].amplitude }.prefix(6))
        }

        let lowest = 1, highest = Guitar.frets - reach + 1
        let positions = Array(lowest...highest)

        /// Wie gut passt Ton `index` auf Saite/Bund, wenn die Hand in Lage `hand` ist (nil: gar nicht greifbar)
        func cost(_ index: Int, string: Int, fret: Int, hand: Int, voicing: Voicing?) -> Double? {
            var cost: Double
            if fret == 0 {
                // Leere Saiten gehören vor allem in die erste Lage
                cost = 0.4 + 0.05 * Double(min(hand, 9))
            } else if fret >= hand && fret < hand + reach {
                cost = 0
            } else if fret == hand + reach || fret == hand - 1 {
                cost = 0.5   // gestreckt
            } else {
                return nil
            }
            if voicing?.frets[string] == fret { cost -= 0.8 }
            return cost + 0.02 * Double(fret)
        }

        /// Beste Zuordnung einer Gruppe in einer Lage: jeder Ton auf eine eigene Saite.
        /// Töne, die nicht greifbar sind, bekommen keine Saite (kosten aber, damit die Lage passt).
        func assign(_ group: [Int], hand: Int) -> (cost: Double, places: [(string: Int, fret: Int)?]) {
            let start = input[group[0]].start
            let voicing = chords.first { $0.start <= start + 0.05 && start < $0.end }?.voicing
            let options = group.map { index in
                Guitar.openStrings.indices.compactMap { string -> (string: Int, fret: Int, cost: Double)? in
                    let fret = input[index].pitch - Guitar.openStrings[string]
                    guard (0...Guitar.frets).contains(fret),
                          let cost = cost(index, string: string, fret: fret, hand: hand, voicing: voicing) else { return nil }
                    return (string, fret, cost)
                }
            }
            var best: (cost: Double, places: [(string: Int, fret: Int)?]) = (.infinity, [])
            var current: [(string: Int, fret: Int)?] = []
            func search(_ position: Int, used: Set<Int>, total: Double) {
                guard total < best.cost else { return }
                if position == group.count { best = (total, current); return }
                for option in options[position] where !used.contains(option.string) {
                    current.append((option.string, option.fret))
                    search(position + 1, used: used.union([option.string]), total: total + option.cost)
                    current.removeLast()
                }
                // Nicht greifbar: weglassen, kostet viel (lauter Ton mehr)
                current.append(nil)
                search(position + 1, used: used, total: total + 3 + 3 * Double(input[group[position]].amplitude))
                current.removeLast()
            }
            search(0, used: [], total: 0)
            return best
        }

        // Musiktheorie: Lagen, in denen die Tonleiter einen sauberen Kasten bildet (viele Tonleitertöne
        // unter den vier Fingern, wie die fünf Kästen der Pentatonik), sind die, in denen man spielt
        var boxCache: [Scale: [Double]] = [:]
        func boxBonus(_ scale: Scale?) -> [Double] {
            guard let scale else { return positions.map { _ in 0 } }
            if let cached = boxCache[scale] { return cached }
            let counts = positions.map { Double(scale.notesUnderHand(at: $0)) }
            let best = counts.max() ?? 1, worst = counts.min() ?? 0
            let bonus = counts.map { best > worst ? -0.35 * ($0 - worst) / (best - worst) : 0 }
            boxCache[scale] = bonus
            return bonus
        }

        // Viterbi über die Gruppen: Lage halten kostet nichts, wechseln kostet – nach einer Pause weniger
        guard !groups.isEmpty else { return ([], []) }
        var choices: [[(cost: Double, places: [(string: Int, fret: Int)?])]] = []
        var total = [Double](repeating: 0, count: positions.count)
        var back: [[Int]] = []
        for (number, group) in groups.enumerated() {
            let box = boxBonus(scale(input[group[0]].start))
            let options = positions.indices.map { index -> (cost: Double, places: [(string: Int, fret: Int)?]) in
                let assignment = assign(group, hand: positions[index])
                return (assignment.cost + box[index], assignment.places)
            }
            choices.append(options)
            if number == 0 {
                total = options.map(\.cost)
                continue
            }
            let gap = input[group[0]].start - input[groups[number - 1][0]].start
            let factor = gap > 1 ? 0.3 : gap > 0.4 ? 0.6 : 1
            var next = total, from = [Int](repeating: 0, count: positions.count)
            for (target, hand) in positions.enumerated() {
                var bestCost = Double.infinity, bestFrom = 0
                for (source, previous) in positions.enumerated() {
                    let move = hand == previous ? 0 : factor * (1 + 0.3 * Double(abs(hand - previous)))
                    let candidate = total[source] + move
                    if candidate < bestCost { bestCost = candidate; bestFrom = source }
                }
                next[target] = bestCost + options[target].cost
                from[target] = bestFrom
            }
            total = next
            back.append(from)
        }
        var state = total.indices.min { total[$0] < total[$1] }!
        var path = [state]
        for from in back.reversed() { state = from[state]; path.append(state) }
        path.reverse()

        // Ergebnis zusammensetzen
        var placed: [PlacedNote] = []
        var position = [Int?](repeating: nil, count: input.count)
        for (number, group) in groups.enumerated() {
            for (slot, index) in group.enumerated() {
                guard let place = choices[number][path[number]].places[slot] else { continue }
                position[index] = placed.count
                placed.append(PlacedNote(note: input[index], string: place.string, fret: place.fret,
                                         technique: techniques[index]))
            }
        }
        // Legato (Hammer-on, Pull-off, Slide) spielt man auf derselben Saite wie den Ton davor
        for index in input.indices {
            guard let from = legatoFrom[index], let target = position[index], let source = position[from] else { continue }
            let string = placed[source].string
            let fret = input[index].pitch - Guitar.openStrings[string]
            guard (0...Guitar.frets).contains(fret), abs(fret - placed[source].fret) <= 7 else { continue }
            placed[target].string = string
            placed[target].fret = fret
            placed[target].fromFret = placed[source].fret
        }
        let hands = groups.indices.map { (time: input[groups[$0][0]].start, fret: positions[path[$0]]) }
        return (placed.sorted { ($0.note.start, $0.string) < ($1.note.start, $1.string) }, hands)
    }
}
