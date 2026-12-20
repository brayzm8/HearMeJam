import Foundation
import FoundationModels

// Die Werkzeuge des Text-Agenten. Das Sprachmodell entscheidet selbst, wann es welches aufruft.
// Jedes Werkzeug schreibt ins Ermittlungsprotokoll und gibt dem Modell eine kurze Textantwort.

/// Sucht Songs bei Genius (dieselbe Suche wie im JAM-Bereich) – breit: mit dem Suchbegriff der KI
/// und gleichzeitig mit mehreren Ausschnitten des Gesungenen. Songs, die bei mehreren Suchen
/// auftauchen, kommen nach oben.
@available(macOS 26.0, *)
struct SearchSongsTool: Tool {
    let name = "searchSongs"
    let description = "Sucht Songs auf Genius anhand von Wörtern aus dem Songtext oder dem Titel. "
        + "Durchsucht automatisch auch weitere Ausschnitte des gesungenen Textes. "
        + "Gibt bis zu sechs Kandidaten zurück (Titel – Interpret)."

    let agent: TextAgent

    @Generable
    struct Arguments {
        @Guide(description: "Suchbegriff: eine markante, korrigierte Wortfolge aus dem gesungenen Text, drei bis acht Wörter")
        var query: String
    }

    func call(arguments: Arguments) async throws -> String {
        await run(query: arguments.query)
    }

    /// Die breite Suche samt Prüfung der besten Treffer. `query` ist der Suchbegriff der KI;
    /// ohne ihn (automatischer Schritt jeder Runde) wird nur mit Deutungen und Ausschnitten gesucht.
    @discardableResult
    func run(query: String?) async -> String {
        guard let token = await SongFinder.token() else {
            await agent.record(.problem, "Kein Genius-Token eingerichtet")
            return "Fehler: Die Songsuche ist nicht eingerichtet."
        }
        let queries = await agent.searchQueries(including: query)
        if let query {
            await agent.record(.search, "Sucht nach „\(query)“ + \(queries.count - 1) weiteren Begriffen")
        } else {
            await agent.record(.search, "Sucht automatisch mit \(queries.count) Begriffen (Deutungen und Ausschnitte)")
        }

        // Alle Suchen gleichzeitig; eine fehlgeschlagene Suche stört die anderen nicht
        let results = await withTaskGroup(of: (Int, [SongFinder.Match]).self) { group in
            for (index, query) in queries.enumerated() {
                group.addTask { (index, (try? await SongFinder.searchGenius(query, token: token)) ?? []) }
            }
            var collected: [(Int, [SongFinder.Match])] = []
            for await result in group { collected.append(result) }
            return collected
        }

        let matches = Self.merge(results)
        guard !matches.isEmpty else {
            await agent.record(.search, "→ keine Treffer")
            return "Keine Treffer. Suche erneut mit einem anderen Ausschnitt oder korrigierten Wörtern."
        }
        await agent.record(.search, "→ " + matches.prefix(3).map { "\($0.title) – \($0.artist)" }.joined(separator: " · "))

        // Die vier besten Treffer gleich selbst prüfen – unabhängig davon, welche die KI wählen würde
        let checked = await withTaskGroup(of: (Int, Int?).self) { group in
            for match in matches.prefix(4) {
                group.addTask {
                    (match.id, await agent.check(title: match.title, artist: match.artist, popularity: match.popularity))
                }
            }
            var scores: [Int: Int] = [:]
            for await (id, score) in group { if let score { scores[id] = score } }
            return scores
        }
        if let best = matches.prefix(4).max(by: { (checked[$0.id] ?? -1) < (checked[$1.id] ?? -1) }),
           let score = checked[best.id] {
            await agent.record(.check, "Geprüft: \(best.title) → \(score) %")
        }
        await agent.solveIfConvincing()

        // Titel und Interpret klar getrennt, damit die KI sie bei checkLyrics nicht vermischt
        return matches.enumerated()
            .map { index, match in
                let score = checked[match.id].map { " (bereits geprüft: \($0) %)" } ?? ""
                return "\(index + 1). Titel: \(match.title) | Interpret: \(match.artist)\(score)"
            }
            .joined(separator: "\n")
    }

    /// Punkte je Song: weiter oben in einer Trefferliste = mehr Punkte, der Suchbegriff der KI und
    /// die Deutungen (Index 0–3) zählen anderthalbfach. Songs aus mehreren Suchen sammeln Punkte.
    /// Versionen desselben Songs („… (Radio Edit)“, „… (Extended Mix)“) zählen zusammen;
    /// vertreten werden sie durch die bekannteste Version.
    private static func merge(_ results: [(Int, [SongFinder.Match])]) -> [SongFinder.Match] {
        var points: [String: Double] = [:]
        var songs: [String: SongFinder.Match] = [:]
        for (queryIndex, matches) in results.sorted(by: { $0.0 < $1.0 }) {
            for (rank, match) in matches.prefix(5).enumerated() {
                let key = songKey(match)
                points[key, default: 0] += Double(5 - rank) * (queryIndex <= 3 ? 1.5 : 1)
                if songs[key] == nil { songs[key] = match } // Treffer sind nach Beliebtheit sortiert
            }
        }
        return points.sorted { $0.value > $1.value }
            .prefix(6)
            .compactMap { songs[$0.key] }
    }

    /// „Smooth Criminal (Radio Edit)“ von Michael Jackson → „smooth criminal|michael jackson“
    private static func songKey(_ match: SongFinder.Match) -> String {
        TextAgent.cleanTitle(match.title) + "|" + match.artist.lowercased()
    }
}

/// Lädt den Songtext eines Kandidaten und misst, wie viel vom bisher Gesungenen darin vorkommt.
/// Den Songtext selbst bekommt das Modell nicht, nur das Ergebnis – das hält sein Gedächtnis klein.
/// Geprüfte Kandidaten merkt sich der Text-Agent als Verdächtige.
@available(macOS 26.0, *)
struct CheckLyricsTool: Tool {
    let name = "checkLyrics"
    let description = "Lädt den Songtext eines Kandidaten und misst, wie gut der gesungene Text dazu passt (0 bis 100 %)."

    let agent: TextAgent

    @Generable
    struct Arguments {
        @Guide(description: "Songtitel des Kandidaten")
        var title: String
        @Guide(description: "Interpret des Kandidaten")
        var artist: String
    }

    func call(arguments: Arguments) async throws -> String {
        // Falls die KI „Titel – Interpret“ zusammen als Titel übergibt: wieder trennen
        var title = arguments.title
        if let range = title.range(of: " – "), title[range.upperBound...].contains(arguments.artist.prefix(4)) {
            title = String(title[..<range.lowerBound])
        }
        await agent.record(.check, "Prüft „\(title)“ – \(arguments.artist)")
        guard let percent = await agent.check(title: title, artist: arguments.artist) else {
            await agent.record(.check, "→ kein Songtext gefunden")
            return "Für diesen Song wurde kein Songtext gefunden. Vermutlich der falsche Kandidat: "
                + "prüfe den nächsten oder suche mit anderen Wörtern erneut."
        }
        await agent.record(.check, "→ \(percent) % Übereinstimmung")
        let advice = percent >= 50
            ? "Das passt gut."
            : "Das passt nicht. Prüfe den nächsten Kandidaten oder suche mit anderen Wörtern erneut."
        return "Übereinstimmung mit dem gesungenen Text: \(percent) %. \(advice)"
    }
}
