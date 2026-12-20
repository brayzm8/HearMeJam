import Foundation
import NaturalLanguage

/// Verfolgt beim Mitsingen Zeile für Zeile, wo man im Songtext ist.
///
/// Start ist die erste Zeile, danach geht es nur vorwärts:
/// 1. Jedes neu erkannte Wort wird mit den nächsten Wörtern der aktuellen Zeile verglichen.
///    Passt es, bleibt man in der Zeile und rückt darin weiter.
/// 2. Sonst wird geprüft, ob schon die nächste Zeile beginnt. Ist die aktuelle Zeile fast
///    zu Ende gesungen, reicht ein passendes Wort, sonst braucht es zwei.
/// 3. Hat die Spracherkennung eine Zeile ganz verschluckt, darf eine übersprungen werden
///    (dafür sind drei passende Wörter nötig).
/// Andere Sprünge gibt es nicht; mit `jump(to:)` kann man eine Zeile von Hand wählen.
struct LyricsFollower {
    /// Wörter je Zeile, leere Zeilen (Abstand zwischen Strophen) sind leer
    private let lines: [[String]]
    /// Aktuelle Zeile (Index in den Songtext-Zeilen)
    private(set) var line: Int
    /// So viele Wörter der aktuellen Zeile sind schon gesungen
    private var position = 0
    /// So viele erkannte Wörter wurden schon verarbeitet
    private var processed = 0
    /// Bisherige Treffer in den nächsten Zeilen: wie weit darin gesungen und wie viele Punkte
    private var upcomingHits: [Int: (position: Int, score: Double)] = [:]

    init?(lines: [String]) {
        self.lines = lines.map(Self.words)
        guard let first = self.lines.firstIndex(where: { !$0.isEmpty }) else { return nil }
        line = first
    }

    /// Von Hand zu einer Zeile springen (Klick auf die Zeile); bisher Erkanntes zählt dann nicht mehr
    mutating func jump(to index: Int, spokenCount: Int) {
        guard lines.indices.contains(index), !lines[index].isEmpty else { return }
        line = index
        position = 0
        upcomingHits = [:]
        processed = spokenCount
    }

    /// Neu erkannte Wörter verarbeiten. `spoken` sind alle bisher erkannten Wörter.
    mutating func update(spoken: [String]) {
        // Das letzte Wort korrigiert die Spracherkennung oft noch („fly“ → „flying“).
        // Es zählt deshalb erst, wenn danach ein weiteres Wort kommt.
        let settled = max(0, spoken.count - 1)
        processed = min(processed, settled)
        for word in spoken[processed..<settled] { feed(word) }
        processed = settled
    }

    private mutating func feed(_ word: String) {
        let current = lines[line]

        // 1. Geht es in der aktuellen Zeile weiter? (ein, zwei nicht erkannte Wörter sind erlaubt)
        if let index = Self.find(word, in: current, from: position) {
            position = index + 1
            if Self.weight(word) >= 1 { upcomingHits = [:] } // klar noch in dieser Zeile
            return
        }

        // 2. Beginnt die nächste Zeile – oder die übernächste, falls eine ganz gefehlt hat?
        for (rank, candidate) in nextLines(after: line).enumerated() {
            var hit = upcomingHits[candidate] ?? (position: 0, score: 0)
            guard let index = Self.find(word, in: lines[candidate], from: hit.position) else { continue }
            hit = (position: index + 1, score: hit.score + Self.weight(word))
            upcomingHits[candidate] = hit

            let currentAlmostDone = current.count - position <= 2
            let needed: Double = rank == 0 ? (currentAlmostDone ? 1 : 2) : 3
            if hit.score >= needed {
                line = candidate
                position = hit.position
                upcomingHits = [:]
            }
            return
        }
    }

    /// Die nächsten beiden Zeilen mit Text
    private func nextLines(after index: Int) -> [Int] {
        Array(lines.indices.filter { $0 > index && !lines[$0].isEmpty }.prefix(2))
    }

    /// Sucht `word` unter den nächsten drei Wörtern ab `start`
    private static func find(_ word: String, in words: [String], from start: Int) -> Int? {
        (start..<min(start + 3, words.count)).first { same(words[$0], word) }
    }

    /// Gleich, bei längeren Wörtern gleicher Anfang („flying“ / „flyin“),
    /// oder gleich klingend („any“ / „annie“) – sobald eines der Wörter nicht ganz kurz ist
    private static func same(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        if a.count >= 4, b.count >= 4, a.prefix(4) == b.prefix(4) { return true }
        return max(a.count, b.count) >= 4 && phoneticKey(a) == phoneticKey(b)
    }

    /// Kurze Füllwörter („I“, „du“) sagen wenig über die Position aus
    private static func weight(_ word: String) -> Double {
        word.count >= 3 ? 1 : 0.5
    }

    /// Erkennt die Sprache des Songtexts und wählt dazu eine Sprache für die Spracherkennung,
    /// z. B. Deutsch → „de-DE“. nil, wenn die Sprache nicht erkennbar ist.
    static func speechLocale(for lines: [String]) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(lines.joined(separator: "\n"))
        guard let code = recognizer.dominantLanguage?.rawValue else { return nil }

        // Whisper kennt praktisch alle gängigen Sprachen; für häufige die übliche Region angeben
        let preferred = ["de": "de-DE", "en": "en-US", "fr": "fr-FR", "es": "es-ES", "it": "it-IT",
                         "pt": "pt-BR", "nl": "nl-NL", "tr": "tr-TR"]
        return preferred[code] ?? code
    }

    /// „de-DE“ → „DE“
    static func shortName(of localeIdentifier: String) -> String {
        String(localeIdentifier.prefix(while: { $0 != "-" })).uppercased()
    }

    /// „Hello, it's me“ → ["hello", "it", "s", "me"]
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }
    }

    /// Klangcode nach dem Soundex-Verfahren: Erster Buchstabe, dann ähnlich klingende Konsonanten
    /// als Ziffern, Vokale fallen weg. „any“ und „annie“ ergeben beide „a500“.
    static func phoneticKey(_ word: String) -> String {
        let letters = Array(word.lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en"))
            .filter(\.isLetter))
        guard let first = letters.first else { return word }
        let groups: [Character: Character] = [
            "b": "1", "f": "1", "p": "1", "v": "1",
            "c": "2", "g": "2", "j": "2", "k": "2", "q": "2", "s": "2", "x": "2", "z": "2",
            "d": "3", "t": "3", "l": "4", "m": "5", "n": "5", "r": "6",
        ]
        var key = String(first)
        var previous = groups[first]
        for letter in letters.dropFirst() {
            let code = groups[letter]
            if let code, code != previous { key.append(code) }
            if letter != "h" && letter != "w" { previous = code } // h/w trennen gleiche Laute nicht
            if key.count == 4 { break }
        }
        return key.padding(toLength: 4, withPad: "0", startingAt: 0)
    }


}
