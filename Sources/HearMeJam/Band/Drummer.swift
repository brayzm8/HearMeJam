import Foundation

/// Ein Schlagzeug-Beat: je Trommel 16 Schritte (Sechzehntel eines Takts) mit Lautstärke 0…1
struct DrumPattern: Equatable {
    /// z. B. „ACHTEL-GROOVE“
    var name: String
    var kick = Array(repeating: Float(0), count: 16)
    var snare = Array(repeating: Float(0), count: 16)
    var hihat = Array(repeating: Float(0), count: 16)
    /// Klick (nur zum Messen der Latenz)
    var click = Array(repeating: Float(0), count: 16)
    /// Achtel zwischen den Schlägen kommen später (Shuffle)
    var swing = false

    /// Reihenfolge wie `DrumSounds.all`: Bassdrum, Snare, Hi-Hat, Klick
    var rows: [[Float]] { [kick, snare, hihat, click] }

    /// Ein Klick auf jedem Schlag
    static let metronome: DrumPattern = {
        var pattern = DrumPattern(name: "KLICK")
        for step in stride(from: 0, to: 16, by: 4) { pattern.click[step] = 1 }
        return pattern
    }()
}

/// Der Schlagzeuger: denkt sich zum Anschlagsmuster der Gitarre einen passenden Beat aus.
///
/// - **Hi-Hat** läuft im Raster der Gitarre mit: Achtel, bei Sechzehntel-Gitarre Sechzehntel,
///   bei sehr schnellen Songs Viertel. Swingt die Gitarre, swingt die Hi-Hat mit.
/// - **Snare** auf 2 und 4. Bei langsamen Songs (unter 80 BPM) oder wenigen Anschlägen nur auf
///   der 3 – halbes Tempo, wie bei einer Ballade.
/// - **Bassdrum** auf der 1 (und der 3), dazu auf den Betonungen der Gitarre: So greifen Gitarre
///   und Schlagzeug ineinander.
enum Drummer {
    static func groove(for guitar: StrumPattern, bpm: Double) -> DrumPattern {
        let feel = guitar.feel
        let halfTime = bpm < 80 || feel == .sparse
        var pattern = DrumPattern(name: "")
        pattern.swing = guitar.swing && feel != .sixteenths

        // Hi-Hat
        if feel == .sixteenths, !pattern.swing, bpm < 120 {
            for step in 0..<16 { pattern.hihat[step] = step % 4 == 0 ? 1 : step % 2 == 0 ? 0.6 : 0.35 }
        } else if bpm > 135 || feel == .sparse {
            for step in stride(from: 0, to: 16, by: 4) { pattern.hihat[step] = 0.8 }
        } else {
            for step in stride(from: 0, to: 16, by: 2) { pattern.hihat[step] = step % 4 == 0 ? 1 : 0.55 }
        }

        // Snare
        if halfTime {
            pattern.snare[8] = 1
        } else {
            pattern.snare[4] = 1
            pattern.snare[12] = 1
        }

        // Bassdrum: Grundschläge, dann höchstens zwei Betonungen der Gitarre (auf Achteln)
        pattern.kick[0] = 1
        if !halfTime { pattern.kick[8] = 1 }
        var added = 0
        for step in guitar.accents where step % 2 == 0 && added < 2
            && pattern.kick[step] == 0 && pattern.snare[step] == 0 {
            pattern.kick[step] = 0.75
            added += 1
        }

        var name: String
        switch feel {
        case .sparse: name = "BALLADE"
        case .quarters: name = "VIERTEL-GROOVE"
        case .eighths: name = "ACHTEL-GROOVE"
        case .sixteenths: name = "SECHZEHNTEL-GROOVE"
        }
        if halfTime, feel != .sparse { name += " · HALBES TEMPO" }
        if pattern.swing { name += " · SHUFFLE" }
        pattern.name = name
        return pattern
    }
}
