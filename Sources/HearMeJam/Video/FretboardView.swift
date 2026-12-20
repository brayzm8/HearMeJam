import SwiftUI

/// Das Griffbrett von oben, wie bei Griffdiagrammen: hohe E-Saite oben, tiefe unten, links der Sattel.
/// - **Griff** (blass): der Akkord, der gerade klingt – so liegt die Hand
/// - **Töne** (leuchtend, mit Namen): was gerade tatsächlich klingt; frisch angeschlagen leuchtet es kurz auf
/// - **Nächster Griff** (Umriss): in der letzten Sekunde vor einem Akkordwechsel, damit die Hand rechtzeitig umgreift
struct FretboardView: View {
    let tab: GuitarTab?
    let time: Double

    var body: some View {
        Canvas { context, size in
            let layout = Layout(size: size)
            drawBoard(context, layout)
            guard let tab else { return }

            // Musiktheorie: der Kasten der Pentatonik, in dem die Hand gerade liegt
            if let scale = tab.scale(at: time), let hand = tab.hand(at: time) {
                drawBox(context, layout, scale: scale, hand: hand)
            }
            let chordIndex = tab.chordIndex(at: time)
            let chord = chordIndex.map { tab.chords[$0] }
            if let chord { drawShape(context, layout, tab.voicing(of: chord, at: time)) }
            if let chord, let next = tab.nextChord(after: time), next.start - time < 1, next.start - chord.end < 0.5 {
                drawGhost(context, layout, tab.voicing(of: next, at: next.start + 0.05))
            }
            for placed in tab.notes(at: time) {
                drawNote(context, layout, placed, age: time - placed.note.start)
            }
        }
    }

    // MARK: Aufteilung

    /// Wo Saiten und Bünde liegen. Die Bünde werden zum Korpus hin schmaler, aber weniger stark als
    /// auf einer echten Gitarre, damit auch die hohen Bünde gut lesbar bleiben.
    struct Layout {
        let size: CGSize
        let labelWidth = 16 * ui
        let openWidth = 24 * ui
        let numbersHeight = 14 * ui

        var boardTop: CGFloat { 6 * ui }
        var boardBottom: CGFloat { size.height - numbersHeight }
        var nut: CGFloat { labelWidth + openWidth }

        /// x der Bundstäbchen 0 (Sattel) … frets
        var fretLines: [CGFloat] {
            let widths = (1...Guitar.frets).map { pow(2, -Double($0) / 30) }
            let total = widths.reduce(0, +)
            var x = nut, result = [nut]
            for width in widths {
                x += CGFloat(width / total) * (size.width - nut)
                result.append(x)
            }
            return result
        }

        /// y einer Saite (0 = tiefes E, unten)
        func y(string: Int) -> CGFloat {
            let spacing = (boardBottom - boardTop) / 6
            return boardBottom - spacing * (CGFloat(string) + 0.5)
        }

        /// Mitte eines Bunds (0 = leere Saite, links vom Sattel)
        func x(fret: Int) -> CGFloat {
            guard fret > 0 else { return labelWidth + openWidth / 2 }
            let lines = fretLines
            return (lines[fret - 1] + lines[fret]) / 2
        }

        var dotRadius: CGFloat { min(9 * ui, (boardBottom - boardTop) / 12 - 1) }
    }

    // MARK: Zeichnen

    private func drawBoard(_ context: GraphicsContext, _ layout: Layout) {
        let lines = layout.fretLines
        let top = layout.boardTop, bottom = layout.boardBottom
        let middle = (top + bottom) / 2

        // Griffbrett-Fläche
        let board = CGRect(x: layout.nut, y: top, width: layout.size.width - layout.nut, height: bottom - top)
        context.fill(Path(roundedRect: board, cornerRadius: 3 * ui), with: .color(.white.opacity(0.035)))

        // Einlagen
        for fret in [3, 5, 7, 9, 15, 17, 19] where fret <= Guitar.frets {
            let x = layout.x(fret: fret), r = 3 * ui
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: middle - r, width: r * 2, height: r * 2)), with: .color(Theme.faint))
        }
        if Guitar.frets >= 12 {
            let x = layout.x(fret: 12), r = 3 * ui, offset = (bottom - top) / 4
            for y in [middle - offset, middle + offset] {
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Theme.faint))
            }
        }

        // Bundstäbchen und Sattel
        for (index, x) in lines.enumerated() {
            let width: CGFloat = index == 0 ? 3 * ui : 1
            context.fill(Path(CGRect(x: x - width / 2, y: top, width: width, height: bottom - top)),
                         with: .color(index == 0 ? .white.opacity(0.7) : Theme.hairline))
        }

        // Saiten: die tiefen sind dicker
        for string in 0..<6 {
            let y = layout.y(string: string)
            let thickness = (1.6 - CGFloat(string) * 0.18) * ui
            context.fill(Path(CGRect(x: layout.labelWidth + 4 * ui, y: y - thickness / 2,
                                     width: layout.size.width - layout.labelWidth - 4 * ui, height: thickness)),
                         with: .color(.white.opacity(0.32)))
            context.draw(Text(Guitar.stringNames[string]).font(Theme.label(9)).foregroundColor(Theme.muted),
                         at: CGPoint(x: layout.labelWidth / 2, y: y))
        }

        // Bundnummern
        for fret in 1...Guitar.frets {
            let marked = [3, 5, 7, 9, 12, 15, 17, 19].contains(fret)
            context.draw(Text("\(fret)").font(Theme.label(8)).foregroundColor(marked ? Theme.muted : Theme.faint),
                         at: CGPoint(x: layout.x(fret: fret), y: layout.size.height - layout.numbersHeight / 2))
        }
    }

    /// Der Kasten: alle Töne der Pentatonik unter den vier Fingern als kleine Ringe, Grundtöne heller.
    /// So sieht man, wo die anderen Töne liegen, die hier passen.
    private func drawBox(_ context: GraphicsContext, _ layout: Layout, scale: Scale, hand: Int) {
        let r = layout.dotRadius * 0.45
        let root = scale.root
        for string in 0..<6 {
            for fret in hand...min(Guitar.frets, hand + 3) where scale.isInBox(string: string, fret: fret, hand: hand) {
                let center = CGPoint(x: layout.x(fret: fret), y: layout.y(string: string))
                let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                let isRoot = Guitar.pitch(string: string, fret: fret) % 12 == root
                context.stroke(Path(ellipseIn: rect), with: .color(isRoot ? Theme.purple.opacity(0.8) : .white.opacity(0.22)),
                               lineWidth: isRoot ? 1.5 : 1)
            }
        }
    }

    /// Der Griff: blasse Punkte; leere Saiten als Ring, nicht gespielte als ×
    private func drawShape(_ context: GraphicsContext, _ layout: Layout, _ voicing: Voicing) {
        let r = layout.dotRadius
        for (string, fret) in voicing.frets.enumerated() {
            let y = layout.y(string: string)
            guard let fret else {
                context.draw(Text("×").font(Theme.label(10)).foregroundColor(Theme.muted),
                             at: CGPoint(x: layout.x(fret: 0), y: y))
                continue
            }
            let rect = CGRect(x: layout.x(fret: fret) - r, y: y - r, width: r * 2, height: r * 2)
            if fret == 0 {
                context.stroke(Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)), with: .color(.white.opacity(0.5)), lineWidth: 1.2)
            } else {
                context.fill(Path(ellipseIn: rect), with: .color(Theme.blue.opacity(0.28)))
                context.stroke(Path(ellipseIn: rect), with: .color(Theme.blue.opacity(0.5)), lineWidth: 1)
            }
        }
    }

    /// Der nächste Griff als gestrichelter Umriss
    private func drawGhost(_ context: GraphicsContext, _ layout: Layout, _ voicing: Voicing) {
        let r = layout.dotRadius
        for (string, fret) in voicing.frets.enumerated() {
            guard let fret, fret > 0 else { continue }
            let y = layout.y(string: string)
            let rect = CGRect(x: layout.x(fret: fret) - r, y: y - r, width: r * 2, height: r * 2)
            context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.45)),
                           style: StrokeStyle(lineWidth: 1, dash: [2.5, 2.5]))
        }
    }

    /// Ein klingender Ton: leuchtender Punkt mit Tonnamen, beim Anschlag kurz größer und heller.
    /// Legato: Linie vom Bund, von dem aus gespielt wurde. Bend: Pfeil nach oben (zur höheren Saite hin,
    /// so wird gezogen) mit „½“ oder „VOLL“.
    private func drawNote(_ context: GraphicsContext, _ layout: Layout, _ placed: GuitarTab.PlacedNote, age: Double) {
        let flash = max(0, 1 - age / 0.25)
        let y = layout.y(string: placed.string)
        if let from = placed.fromFret, age < 0.6 {
            let x1 = layout.x(fret: from), x2 = layout.x(fret: placed.fret)
            context.fill(Path(CGRect(x: min(x1, x2), y: y - 1.5 * ui, width: abs(x2 - x1), height: 3 * ui)),
                         with: .color(Theme.purple.opacity(0.7 * (1 - age / 0.6))))
            if let technique = placed.technique {
                context.draw(Text(technique.symbol).font(.system(size: 9 * ui, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.purple), at: CGPoint(x: (x1 + x2) / 2, y: y - layout.dotRadius - 5 * ui))
            }
        }
        if let amount = placed.technique?.bendAmount, amount > 0 {
            let x = layout.x(fret: placed.fret), top = y - layout.dotRadius * 2.6
            var arrow = Path()
            arrow.move(to: CGPoint(x: x, y: y - layout.dotRadius))
            arrow.addLine(to: CGPoint(x: x, y: top))
            arrow.move(to: CGPoint(x: x - 3 * ui, y: top + 4 * ui))
            arrow.addLine(to: CGPoint(x: x, y: top))
            arrow.addLine(to: CGPoint(x: x + 3 * ui, y: top + 4 * ui))
            context.stroke(arrow, with: .color(Theme.purple), lineWidth: 1.5 * ui)
            context.draw(Text(GuitarTab.Technique.amount(amount)).font(.system(size: 8 * ui, weight: .heavy, design: .monospaced))
                .foregroundColor(.white), at: CGPoint(x: x + 5 * ui, y: top + 2 * ui), anchor: .leading)
        }
        let r = layout.dotRadius * (1 + 0.18 * flash)
        let center = CGPoint(x: layout.x(fret: placed.fret), y: layout.y(string: placed.string))
        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)

        if flash > 0 {
            var glow = context
            glow.addFilter(.blur(radius: 6 * ui))
            glow.fill(Path(ellipseIn: rect.insetBy(dx: -3 * ui, dy: -3 * ui)), with: .color(Theme.purple.opacity(0.8 * flash)))
        }
        context.fill(Path(ellipseIn: rect), with: .linearGradient(
            Gradient(colors: [Theme.blue, Theme.purple]),
            startPoint: CGPoint(x: rect.minX, y: rect.minY), endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
        context.draw(Text(Guitar.noteNames[placed.note.pitch % 12])
            .font(.system(size: 8 * ui, weight: .bold, design: .monospaced))
            .foregroundColor(.white), at: center)
    }
}

/// Die Tabulatur als Leiste, die unter dem Abspielkopf durchläuft – wie Noten, die man mitliest.
/// Sechs Linien (hohe E-Saite oben), darauf die Bundnummern; darüber die Akkordnamen.
/// Ziehen mit der Maus spult vor und zurück.
struct TabStrip: View {
    let tab: GuitarTab?
    let time: Double
    let seek: (Double) -> Void

    /// Sichtbar: so viele Sekunden vor und nach dem Abspielkopf
    private let past = 1.5
    private let ahead = 5.5

    @State private var dragStart: Double?

    /// Tab-Schreibweise: 7 · 7b9 (Bend) · 7b9r (Bend und zurück) · /9 (Slide) · h7 (Hammer-on) · p5 (Pull-off)
    static func notation(_ placed: GuitarTab.PlacedNote) -> String {
        let fret = "\(placed.fret)"
        switch placed.technique {
        case .bend(let semitones): return "\(fret)b\(placed.fret + semitones)"
        case .bendRelease(let semitones): return "\(fret)b\(placed.fret + semitones)r"
        case .some(let technique): return technique.symbol + fret
        case nil: return fret
        }
    }

    var body: some View {
        Canvas { context, size in
            let chordRow = 14 * ui
            let left = 16 * ui
            let width = size.width - left
            let top = chordRow + 4 * ui, bottom = size.height - 4 * ui
            let spacing = (bottom - top) / 5
            func x(_ t: Double) -> CGFloat { left + CGFloat((t - time + past) / (past + ahead)) * width }
            func y(_ string: Int) -> CGFloat { bottom - CGFloat(string) * spacing }

            // Linien
            for string in 0..<6 {
                context.fill(Path(CGRect(x: left, y: y(string), width: width, height: 1)), with: .color(Theme.hairline))
                context.draw(Text(Guitar.stringNames[string]).font(Theme.label(8)).foregroundColor(Theme.faint),
                             at: CGPoint(x: left / 2, y: y(string)))
            }

            guard let tab else { return }
            let from = time - past, to = time + ahead

            // Akkordnamen mit kleinem Strich, wo der Akkord beginnt
            for chord in tab.chords where chord.end > from && chord.start < to {
                let isCurrent = chord.start <= time && time < chord.end
                let start = max(chord.start, from)
                context.fill(Path(CGRect(x: x(chord.start), y: 2 * ui, width: 1, height: bottom - 2 * ui)),
                             with: .color(Theme.hairline))
                context.draw(Text(chord.chord.name)
                    .font(.system(size: 10 * ui, weight: .heavy).width(.condensed))
                    .foregroundColor(isCurrent ? Theme.purple : Theme.muted),
                             at: CGPoint(x: x(start) + 3 * ui, y: chordRow / 2 + 1), anchor: .leading)
            }

            // Schläge: kleine Striche über den Linien
            for chord in tab.chords where chord.end > from && chord.start < to {
                for strum in chord.strums where strum > from && strum < to {
                    context.fill(Path(CGRect(x: x(strum) - 0.5, y: top - 5 * ui, width: 1.5, height: 4 * ui)),
                                 with: .color(strum <= time ? Theme.muted : .white.opacity(0.8)))
                }
            }

            // Bundnummern
            for placed in tab.notes where placed.note.end > from - 1 && placed.note.start < to {
                let point = CGPoint(x: x(placed.note.start), y: y(placed.string))
                guard point.x >= left else { continue }
                let isSounding = placed.note.start <= time && time < placed.note.end
                let label = Text(Self.notation(placed))
                    .font(.system(size: 9 * ui, weight: .bold, design: .monospaced))
                    .foregroundColor(isSounding ? Color.white : placed.note.start < time ? Theme.muted : Color.white.opacity(0.85))
                let resolved = context.resolve(label)
                let textSize = resolved.measure(in: size)
                let box = CGRect(x: point.x - textSize.width / 2 - 2 * ui, y: point.y - textSize.height / 2,
                                 width: textSize.width + 4 * ui, height: textSize.height)
                context.fill(Path(roundedRect: box, cornerRadius: 2 * ui),
                             with: isSounding ? .linearGradient(Gradient(colors: [Theme.blue, Theme.purple]),
                                                                startPoint: box.origin, endPoint: CGPoint(x: box.maxX, y: box.maxY))
                                              : .color(Theme.background))
                context.draw(resolved, at: point)
            }

            // Abspielkopf
            context.fill(Path(CGRect(x: x(time), y: 0, width: 1.5, height: size.height)), with: .color(.white.opacity(0.85)))
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { value in
                let start = dragStart ?? time
                if dragStart == nil { dragStart = time }
                // Nach links ziehen = vorspulen, wie beim Blättern
                let secondsPerPoint = (past + ahead) / Double(max(1, 600 * ui))
                seek(start - Double(value.translation.width) * secondsPerPoint)
            }
            .onEnded { _ in dragStart = nil })
    }
}
