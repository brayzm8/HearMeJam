import Foundation

/// Wie gespielt wird: Bend, Slide, Hammer-on, Pull-off – und ob ein Akkord geschlagen oder gezupft wird.
///
/// Zwei Dinge verraten die Technik:
/// - **Tonhöhenverlauf** (`Note.bend`): Wird ein Ton allmählich höher und kommt evtl. wieder zurück,
///   ist es ein Bend. Gleitet er schnell oder weit zu einem neuen Ton, ist es ein Slide.
/// - **Anschlag** (`Note.attack`): Ein neuer Ton ohne plötzlichen Lautstärkesprung wurde nicht
///   angeschlagen – also Hammer-on (höher), Pull-off (tiefer) oder Slide.
extension GuitarTab {
    enum Technique: Equatable {
        /// Saite gezogen, um so viele Halbtöne (1 = ½ Ton, 2 = ganzer Ton)
        case bend(Int)
        /// gezogen und wieder losgelassen
        case bendRelease(Int)
        case slideUp, slideDown, hammerOn, pullOff

        /// Kurzschrift wie in Tabulaturen: 7b, /9, h7, p5
        var symbol: String {
            switch self {
            case .bend: return "b"
            case .bendRelease: return "br"
            case .slideUp: return "/"
            case .slideDown: return "\\"
            case .hammerOn: return "h"
            case .pullOff: return "p"
            }
        }

        var name: String {
            switch self {
            case .bend(let semitones): return "BEND \(Self.amount(semitones))"
            case .bendRelease(let semitones): return "BEND \(Self.amount(semitones)) + ZURÜCK"
            case .slideUp, .slideDown: return "SLIDE"
            case .hammerOn: return "HAMMER-ON"
            case .pullOff: return "PULL-OFF"
            }
        }

        /// Um so viele Halbtöne wird gezogen (0 ohne Bend)
        var bendAmount: Int {
            switch self {
            case .bend(let semitones), .bendRelease(let semitones): return semitones
            default: return 0
            }
        }

        /// ½, VOLL, 1½ – so sagt man es bei Bends
        static func amount(_ semitones: Int) -> String {
            switch semitones {
            case 1: return "½"
            case 2: return "VOLL"
            case 3: return "1½"
            default: return "\(semitones)"
            }
        }
    }

    /// Geschlagen (mehrere Saiten auf einmal) oder gezupft (Saite für Saite)
    enum Style: Equatable {
        case strummed, picked

        var name: String {
            switch self {
            case .strummed: return "GESCHLAGEN"
            case .picked: return "GEZUPFT"
            }
        }
    }

    /// So viel lauter (dB) wird es mindestens, wenn eine Saite angeschlagen wird
    static let pickAttack: Float = 4
    /// Ab dieser Abweichung (Halbtöne) zählt ein Ton als gezogen bzw. gerutscht
    private static let glideThreshold: Float = 0.6

    // MARK: Techniken der einzelnen Töne

    /// Technik je Ton und – bei Legato (Hammer-on, Pull-off, Slide) – von welchem Ton aus.
    /// Die Erkennung meldet die gezogene Tonhöhe eines Bends (und das Zurücklassen) oft als eigene
    /// Töne; die werden hier mit dem Bend-Ton zusammengelegt.
    static func techniques(of original: [Note]) -> (notes: [Note], techniques: [Technique?], legatoFrom: [Int?]) {
        var input = original
        var techniques = [Technique?](repeating: nil, count: input.count)
        var legato = [Int?](repeating: nil, count: input.count)
        var removed = Set<Int>()

        /// Steht der Ton allein (kein anderer setzt fast gleichzeitig ein)? Legato gibt es nur bei Einzeltönen.
        func isAlone(_ index: Int) -> Bool {
            !input.indices.contains { $0 != index && !removed.contains($0) && abs(input[$0].start - input[index].start) < 0.05 }
        }
        /// Ein Ton, der ohne Anschlag direkt aus `index` hervorgeht (gleiche Saite, Legato)
        func follower(of index: Int, pitch: Int, within range: ClosedRange<Double>) -> Int? {
            input.indices.first { other in
                other != index && !removed.contains(other) && input[other].pitch == pitch
                    && range.contains(input[other].start) && input[other].attack < pickAttack
            }
        }
        /// Bend von `index` um `semitones`, der Ton `target` ist nur die gezogene Tonhöhe.
        /// Kommt danach die Ausgangstonhöhe ohne Anschlag zurück, wurde der Bend wieder gelöst.
        func bend(_ index: Int, by semitones: Int, target: Int?) {
            var release = false
            if let target {
                removed.insert(target)
                input[index].end = max(input[index].end, input[target].end)
                if let back = follower(of: target, pitch: input[index].pitch,
                                       within: input[target].start...(input[target].end + 0.1)) {
                    removed.insert(back)
                    input[index].end = max(input[index].end, input[back].end)
                    release = true
                }
            } else if let last = input[index].bend.last, Float(semitones) - last >= 0.6 {
                release = true
            }
            techniques[index] = release ? .bendRelease(semitones) : .bend(semitones)
        }

        for index in input.indices where !removed.contains(index) {
            let note = input[index]

            // 1. Der Ton selbst wird höher, während er klingt (die Erkennung hat ihn nicht geteilt)
            if techniques[index] == nil, let rise = rise(of: index, in: input, removed: removed) {
                // Neue Töne ohne Anschlag auf dem Weg nach oben: die gezogene Tonhöhe (die höchste zählt)
                let targets = input.indices.filter { other in
                    other != index && !removed.contains(other)
                        && (note.pitch + 1)...(note.pitch + max(3, rise.semitones + 1)) ~= input[other].pitch
                        && input[other].start > rise.startTime - 0.05 && input[other].start < note.end + 0.12
                        && input[other].attack < pickAttack
                }
                let target = targets.max { input[$0].pitch < input[$1].pitch }
                let semitones = target.map { input[$0].pitch - note.pitch } ?? rise.semitones
                if let target, semitones > 3 || rise.frames < 4 {
                    techniques[target] = .slideUp   // schnell oder weit: Slide zum neuen Ton
                    legato[target] = index
                } else if semitones <= 3 {
                    for other in targets where other != target { removed.insert(other) }
                    bend(index, by: semitones, target: target)
                }
                continue
            }

            // 2. Neuer Ton direkt nach dem vorigen, ohne Anschlag: Bend, Slide, Hammer-on oder Pull-off
            guard techniques[index] == nil, note.attack < 3 * pickAttack, isAlone(index),
                  let previous = input.indices.last(where: { other in
                      other < index && !removed.contains(other) && input[other].start < note.start - 0.03
                          && abs(input[other].end - note.start) < 0.1
                  }) else { continue }
            let step = note.pitch - input[previous].pitch
            guard (1...5).contains(abs(step)) else { continue }
            if case .bend = techniques[previous] { continue }
            if case .bendRelease = techniques[previous] { continue }

            // Zwischentöne beim Übergang? Ein Sprung (Hammer-on, Pull-off) verschmiert in der Kurve
            // höchstens über ein, zwei Frames; ein Slide geht hörbar durch die Bünde
            let between = glideFrames(from: input[previous], to: note)
            // Beim Rutschen werden die Obertöne höher und damit heller – das sieht aus wie ein leichter
            // Anschlag. Ohne deutliches Gleiten muss es also wirklich still bleiben.
            guard note.attack < pickAttack || between >= 3 else { continue }
            if between >= 6 && (1...3).contains(step) && legato[previous] == nil {
                // langsam hochgezogen: ein Bend vom vorigen Ton aus
                bend(previous, by: step, target: index)
            } else if between >= (abs(step) <= 2 ? 3 : 2) {
                techniques[index] = step > 0 ? .slideUp : .slideDown
                legato[index] = previous
            } else {
                techniques[index] = step > 0 ? .hammerOn : .pullOff
                legato[index] = previous
            }
        }

        // Hoch und ohne Anschlag zurück auf denselben Ton (1–3 Halbtöne): Das ist kein Slide hin und
        // zurück, sondern ein Bend, der wieder gelöst wird
        for up in input.indices where techniques[up] == .slideUp && !removed.contains(up) {
            guard let from = legato[up], (1...3).contains(input[up].pitch - input[from].pitch),
                  let back = input.indices.first(where: { legato[$0] == up && input[$0].pitch == input[from].pitch })
            else { continue }
            removed.insert(up)
            removed.insert(back)
            input[from].end = max(input[from].end, input[back].end)
            techniques[from] = .bendRelease(input[up].pitch - input[from].pitch)
        }

        // Entfernte Töne herausnehmen und die Verweise neu nummerieren
        let kept = input.indices.filter { !removed.contains($0) }
        var newIndex = [Int?](repeating: nil, count: input.count)
        for (position, index) in kept.enumerated() { newIndex[index] = position }
        return (kept.map { input[$0] }, kept.map { techniques[$0] }, kept.map { legato[$0].flatMap { newIndex[$0] } })
    }

    /// Steigt die Tonhöhe des Tons deutlich an (mindestens einen Halbton)? Gezählt werden nur Frames,
    /// in denen kein anderer angeschlagener Ton in der Nähe klingt – der würde die Kurve verfälschen.
    private static func rise(of index: Int, in notes: [Note], removed: Set<Int>)
        -> (semitones: Int, frames: Int, startTime: Double)? {
        let note = notes[index]
        guard note.bend.count >= 6 else { return nil }
        // Anfang muss auf der Tonhöhe liegen (sonst ist es der Ausklang eines Legato-Übergangs)
        let opening = note.bend.prefix(3).sorted()[1]
        guard abs(opening) <= 0.4 else { return nil }
        let neighbours = notes.indices.filter { other in
            other != index && !removed.contains(other) && abs(notes[other].pitch - note.pitch) <= 4
                && notes[other].attack >= pickAttack && notes[other].end > note.start && notes[other].start < note.end
        }
        let deviation = note.bend.enumerated().map { frame, value -> Float in
            let time = note.start + Double(frame) / 86
            let disturbed = neighbours.contains { notes[$0].start <= time && time < notes[$0].end }
            return disturbed ? 0 : value - opening
        }
        guard let peak = deviation.max(), peak >= 1,
              deviation.filter({ $0 >= glideThreshold }).count >= 4,
              let riseStart = deviation.firstIndex(where: { $0 >= 0.3 }),
              let riseEnd = deviation.firstIndex(where: { $0 >= 0.9 * peak }) else { return nil }
        return (Int(peak.rounded()), riseEnd - riseStart, note.start + Double(riseStart) / 86)
    }

    /// Wie viele Frames am Ende des alten und Anfang des neuen Tons liegen zwischen beiden Tonhöhen?
    /// (Viele: gleitend – ein Bend ist dabei langsamer als ein Slide.)
    private static func glideFrames(from: Note, to: Note) -> Int {
        let step = Float(to.pitch - from.pitch)
        // beide Kurven relativ zum alten Ton
        let path = from.bend.suffix(10) + to.bend.prefix(6).map { $0 + step }
        let margin: Float = 0.5
        return path.filter { step > 0 ? $0 >= margin && $0 <= step - margin : $0 <= -margin && $0 >= step + margin }.count
    }

    // MARK: Geistertöne

    /// Jeder neue Ton braucht einen Anschlag oder einen Finger der Greifhand (Hammer-on, Pull-off,
    /// Slide, Bend). Ein Ton ohne beides, der nicht zusammen mit einem angeschlagenen Ton einsetzt
    /// (wie in einem Akkord) und entweder kurz vorher schon klang oder schwach ist, kommt vom
    /// Mitschwingen anderer Saiten, von Obertönen oder Resten der Band – er fällt weg.
    static func droppingGhosts(_ notes: [Note], techniques: [Technique?], legatoFrom: [Int?])
        -> (notes: [Note], techniques: [Technique?], legatoFrom: [Int?]) {
        let isLegatoSource = Set(legatoFrom.compactMap { $0 })
        let ghost = notes.indices.map { index -> Bool in
            let note = notes[index]
            guard techniques[index] == nil, note.attack < pickAttack, !isLegatoSource.contains(index) else { return false }
            let withPick = notes.contains { $0.attack >= pickAttack && abs($0.start - note.start) < 0.05 }
            guard !withPick else { return false }
            let rangBefore = notes.contains { $0.pitch == note.pitch && $0.start < note.start - 0.03 && note.start - $0.end < 0.5 }
            return rangBefore || note.amplitude < 0.45
        }
        let kept = notes.indices.filter { !ghost[$0] }
        var newIndex = [Int?](repeating: nil, count: notes.count)
        for (position, index) in kept.enumerated() { newIndex[index] = position }
        return (kept.map { notes[$0] }, kept.map { techniques[$0] }, kept.map { legatoFrom[$0].flatMap { newIndex[$0] } })
    }

    // MARK: Geschlagen oder gezupft

    /// Für jeden Akkord: geschlagen oder gezupft, und bei geschlagenen die einzelnen Schläge
    static func styles(of chords: [ChordSpan], notes: [PlacedNote]) -> [ChordSpan] {
        chords.map { span in
            var span = span
            let inside = notes.filter { $0.note.start >= span.start - 0.02 && $0.note.start < span.end }
                .sorted { $0.note.start < $1.note.start }
            // Gruppen: Töne, die kurz hintereinander einsetzen, gehören zu einem Anschlag
            var groups: [[PlacedNote]] = []
            for placed in inside {
                if let last = groups.last?.last, placed.note.start - last.note.start < 0.05 {
                    groups[groups.count - 1].append(placed)
                } else {
                    groups.append([placed])
                }
            }
            // Ein Schlag: drei oder mehr Saiten kurz **nacheinander** – das Plektrum braucht 10–50 ms über
            // die Saiten. Setzen mehrere Töne im selben Augenblick ein, ist es gezupft (Daumen und Finger
            // zugleich) oder die Erkennung meldet noch klingende Saiten neu.
            func isStrum(_ group: [PlacedNote]) -> Bool {
                let starts = group.map(\.note.start)
                return Set(group.map(\.string)).count >= 3 && (starts.max()! - starts.min()!) >= 0.008
            }
            let together = groups.filter(isStrum).map(\.count).reduce(0, +)
            let hasFullStrum = groups.contains { isStrum($0) && Set($0.map(\.string)).count >= 4 }
            span.style = hasFullStrum && Double(together) >= 0.45 * Double(inside.count) ? .strummed : .picked
            return span
        }
    }
}

// MARK: Schläge und Schlagrichtung aus dem Ton

extension GuitarTab {
    /// Findet in geschlagenen Abschnitten jeden einzelnen Schlag – mit dem Anschlags-Detektor der BAND,
    /// der auch leise Aufschläge hört. (Ab- oder Aufschlag lässt sich am Ton nicht verlässlich
    /// unterscheiden, deshalb nur der Zeitpunkt.)
    static func addStrums(to tab: GuitarTab, samples: [Float], sampleRate: Double) -> GuitarTab {
        guard tab.chords.contains(where: { $0.style == .strummed }) else { return tab }
        var detector = OnsetDetector(sampleRate: sampleRate)
        var onsets: [Double] = []
        samples.withUnsafeBufferPointer { all in
            var position = 0
            while position < all.count {
                let end = min(all.count, position + 1024)
                onsets += detector.process(UnsafeBufferPointer(rebasing: all[position..<end]),
                                           startTime: Double(position) / sampleRate).map(\.time)
                position = end
            }
        }
        var result = tab
        for index in result.chords.indices where result.chords[index].style == .strummed {
            let span = result.chords[index]
            result.chords[index].strums = onsets.filter { $0 >= span.start - 0.03 && $0 < span.end - 0.03 }
        }
        return result
    }
}
