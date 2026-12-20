import Foundation

/// Die Wort-Spur des Text-Agenten: Welche markanten Wörter aus dem Gesang kommen irgendwo im
/// Songtext vor – unabhängig von Reihenfolge und Zusammenhang? Hilft, wenn nur Bruchstücke
/// gesungen oder viele Wörter falsch verstanden wurden und deshalb kaum ganze Passagen passen.
///
/// Füllwörter („ich“, „the“) zählen nicht, typische Songwörter („love“, „Herz“) nur wenig,
/// lange seltene Wörter („Ägypter“, „Ewigkeit“) viel.
enum Keywords {
    /// Ab so vielen markanten Wörtern zählt die Wort-Spur überhaupt …
    static let minimumCount = 5
    /// … und nur, wenn sie zusammen genug Gewicht haben (ein normales Wort ≈ 1, „love“ nur 0,3).
    /// Sonst würden sechs Floskeln wie „come take away tonight baby“ zu vielen Songs passen.
    static let minimumWeight = 4.0
    /// Höchstwert der Wort-Spur allein – zusammenhängende Passagen bleiben der stärkere Beweis
    static let maximumScore = 80

    /// Markante Wörter mit Gewicht, jedes nur einmal
    static func distinctive(_ words: [String]) -> [(word: String, weight: Double)] {
        var seen = Set<String>()
        return words.compactMap { word in
            guard word.count >= 3, !stopwords.contains(word), seen.insert(word).inserted else { return nil }
            return (word, weight(of: word))
        }
    }

    /// Anteil (0–100) der markanten gesungenen Wörter, die im Songtext vorkommen, gewichtet nach Seltenheit.
    /// 0, wenn es zu wenige oder nur gewöhnliche Wörter gibt.
    static func score(sung: [String], lyrics: [String]) -> Int {
        let keywords = distinctive(sung)
        guard keywords.count >= minimumCount,
              keywords.reduce(0, { $0 + $1.weight }) >= minimumWeight else { return 0 }

        let lyricWords = Set(lyrics)
        let longWords = lyricWords.filter { $0.count >= 5 }
        let lyricSounds = Dictionary(grouping: longWords, by: LyricsFollower.phoneticKey)

        var found = 0.0, total = 0.0
        for (word, weight) in keywords {
            total += weight
            if lyricWords.contains(word) {
                found += weight
            } else if soundsLike(word, lyricSounds) {
                found += weight * 0.9 // klingt gleich („nightmare“ / „nitemare“)
            } else if word.count >= 5, longWords.contains(where: { sameStem(word, $0) }) {
                found += weight * 0.8 // gleicher Wortstamm („ägypters“ / „ägypter“)
            }
        }
        return min(maximumScore, Int(found / total * 100))
    }

    /// Klingt wie ein Wort im Songtext. Nur bei längeren Wörtern mit fast gleicher Länge –
    /// sonst klingt zu viel gleich („good“ / „geht“, „bring“ / „bringen“).
    private static func soundsLike(_ word: String, _ lyricSounds: [String: [String]]) -> Bool {
        guard word.count >= 5, let candidates = lyricSounds[LyricsFollower.phoneticKey(word)] else { return false }
        return candidates.contains { abs($0.count - word.count) <= 1 }
    }

    /// Gleicher Wortstamm: nur die Endung ist anders („escape“ / „escaping“, „liebe“ / „lieben“),
    /// aber nicht bloß der Anfang gleich („reality“ / „realize“)
    private static func sameStem(_ a: String, _ b: String) -> Bool {
        let shorter = min(a.count, b.count)
        guard shorter >= 5, max(a.count, b.count) - shorter <= 3 else { return false }
        let common = zip(a, b).prefix(while: { $0 == $1 }).count
        return common >= max(5, shorter - 1)
    }

    /// Die markantesten Wörter als Suchbegriff, z. B. „ägypter ewigkeit könig rio“
    static func searchQuery(from words: [String], count: Int = 5) -> String? {
        let best = distinctive(words).sorted { $0.weight > $1.weight }.prefix(count).map(\.word)
        return best.count >= 3 ? best.joined(separator: " ") : nil
    }

    /// Längere Wörter sind seltener und damit aussagekräftiger; typische Songwörter zählen wenig
    private static func weight(of word: String) -> Double {
        let byLength = min(2.0, 0.6 + 0.1 * Double(word.count))
        return commonInLyrics.contains(word) ? byLength * 0.3 : byLength
    }

    /// Füllwörter (Deutsch und Englisch) – sagen nichts über den Song aus
    private static let stopwords: Set<String> = [
        // Deutsch
        "der", "die", "das", "den", "dem", "des", "ein", "eine", "einen", "einem", "einer", "eines",
        "und", "oder", "aber", "doch", "denn", "weil", "wenn", "dass", "als", "wie", "ob", "noch",
        "ich", "du", "er", "sie", "es", "wir", "ihr", "mich", "dich", "sich", "uns", "euch", "mir", "dir",
        "ihm", "ihn", "ihnen", "mein", "meine", "meinen", "meinem", "meiner", "dein", "deine", "deinen",
        "deinem", "deiner", "sein", "seine", "ihre", "unser", "unsere", "nicht", "kein", "keine", "nur",
        "auch", "schon", "mal", "dann", "jetzt", "hier", "da", "dort", "so", "ja", "nein", "mit", "von",
        "vor", "nach", "bei", "aus", "auf", "für", "über", "unter", "durch", "ohne", "gegen", "zum", "zur",
        "bin", "bist", "ist", "sind", "seid", "war", "waren", "hab", "habe", "hast", "hat", "haben",
        "wird", "werden", "kann", "kannst", "will", "willst", "muss", "soll", "was", "wer", "wo", "wann",
        "immer", "alles", "alle", "viel", "mehr", "ganz", "sehr", "man", "nur", "einfach", "gibt",
        // Englisch
        "the", "and", "but", "for", "nor", "yet", "you", "your", "yours", "she", "her", "his", "him",
        "they", "them", "their", "our", "ours", "its", "this", "that", "these", "those", "are", "was",
        "were", "been", "being", "have", "has", "had", "does", "did", "will", "would", "can", "could",
        "shall", "should", "may", "might", "must", "not", "all", "any", "some", "with", "from", "into",
        "onto", "out", "off", "over", "under", "about", "just", "now", "then", "there", "here", "when",
        "what", "who", "how", "why", "where", "which", "too", "very", "got", "get", "gonna", "wanna",
        "don", "can't", "won", "ain", "yeah", "ooh", "oh", "uh", "hey", "na", "la", "da",
    ]

    /// Wörter, die in sehr vielen Songs vorkommen – zählen nur wenig
    private static let commonInLyrics: Set<String> = [
        "love", "baby", "heart", "night", "time", "life", "feel", "know", "want", "need", "never",
        "always", "tonight", "girl", "boy", "dance", "light", "away", "world", "dream", "eyes", "say",
        "come", "go", "let", "make", "take", "like", "one", "way", "day", "back", "little", "right",
        "liebe", "herz", "nacht", "zeit", "leben", "immer", "nie", "niemals", "welt", "traum", "augen",
        "gehen", "kommen", "machen", "sagen", "weiß", "heute", "morgen", "gestern", "allein", "zusammen",
    ]
}
