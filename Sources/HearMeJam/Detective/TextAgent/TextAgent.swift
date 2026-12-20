import Foundation
import FoundationModels

/// Der Text-Agent: erkennt selbstständig am gesungenen Text, welcher Song das ist.
/// Einer der Agenten im DETECTIVE-Bereich (siehe Agent).
///
/// Laufende Ermittlung (vollautomatisch):
/// 1. Hört dauerhaft zu; alles Gehörte sammelt sich an, auch über Pausen hinweg.
/// 2. Ab den ersten Wörtern startet eine Runde: Apples lokales Sprachmodell (Apple Intelligence)
///    entscheidet selbst, wonach es sucht und welche Kandidaten es prüft.
/// 3. Geprüfte Kandidaten bleiben als Verdächtige erhalten, samt ihrem Songtext. Bei jedem neuen
///    Wort werden sie sofort (ohne KI) mit dem längeren Text neu bewertet.
/// 4. Erreicht ein Verdächtiger genug Übereinstimmung, ist der Fall gelöst. Sonst folgt direkt
///    die nächste Runde mit allem bisher Gehörten und der Liste der Verdächtigen.
@available(macOS 26.0, *)
@MainActor
final class TextAgent: ObservableObject {
    enum Phase: Equatable {
        case idle, listening, investigating, solved
        case unavailable(String)
    }

    /// Ein Eintrag im Ermittlungsprotokoll
    struct LogEntry: Identifiable {
        enum Kind { case listen, search, check, verdict, problem }
        let id = UUID()
        let kind: Kind
        let text: String
    }

    /// Ein geprüfter Kandidat mit seiner aktuellen Übereinstimmung (0–100 %)
    struct Suspect: Identifiable, Equatable {
        let title: String
        let artist: String
        var score: Int
        /// Bekanntheit, entscheidet bei gleichem Score (Original vor Cover)
        var popularity = 0
        var id: String { TextAgent.key(title, artist) }
    }

    /// Ergebnis des Deutens: wie die gehörte Zeile im Original wahrscheinlich heißt
    @Generable
    struct Corrections {
        @Guide(description: "Drei mögliche richtige Fassungen der Zeile, mit korrigierten Hörfehlern", .count(3))
        var versions: [String]
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var suspects: [Suspect] = []
    @Published private(set) var solution: Suspect?
    @Published private(set) var reasoning: String?
    @Published private(set) var log: [LogEntry] = []

    let transcriber = LiveTranscriber()

    /// Ab so vielen Wörtern startet die erste Runde
    private static let minimumWords = 3
    /// Gelöst erst ab so vielen gesungenen Wörtern – bei sehr kurzem Text sind Treffer Zufall
    private static let minimumWordsToSolve = 6
    /// Ab dieser Übereinstimmung gilt der Fall als gelöst
    private static let solvedScore = 60
    /// Für den Abgleich zählen die letzten so vielen Wörter (Gerede vor dem Singen fällt raus)
    private static let comparedWords = 80

    /// Alles bisher Gehörte
    private var heard = ""
    /// Stand des Gehörten zu Beginn der letzten Runde
    private var heardAtLastRound = ""
    /// Songtexte geprüfter Kandidaten, damit sie nicht erneut geladen werden müssen
    private var lyricsCache: [String: [String]] = [:]
    private var missingLyrics: Set<String> = []
    private var investigation: Task<Void, Never>?
    /// Titel, bei denen schon nach anderen Versionen (Original/Cover) gesucht wurde bzw. gerade wird
    private var versionsChecked: Set<String> = []
    private var versionsPending: Set<String> = []
    /// Korrigierte Fassungen der aktuellen Runde (vom Deuten), fließen in die breite Suche ein
    private var corrections: [String] = []
    /// Nachversuche ohne neue Wörter; jede Runde deutet etwas anders
    private var retries = 0
    private static let maximumRetries = 2

    private static let interpreterInstructions = """
        Eine Spracherkennung hat gesungenen Text aufgeschrieben. Sie macht typische Fehler: \
        Namen werden zu ähnlich klingenden häufigen Wörtern (Annie → any, Billie → billy), \
        Wörter werden getrennt oder zusammengezogen (fantasy → fanta sea, wonderwall → wonder wall). \
        Schlage vor, wie die Zeile im Original-Songtext wahrscheinlich heißt.
        """

    private static let instructions = """
        Du bist ein Song-Detektiv. Du bekommst gesungenen Text, den eine Spracherkennung \
        aufgeschrieben hat. Er enthält oft falsch verstandene Wörter, zum Beispiel \
        „fanta sea“ statt „fantasy“, „wonder wall“ statt „wonderwall“ oder ein häufiges Wort \
        statt eines ähnlich klingenden Namens („any“ statt „Annie“). \
        Du bekommst außerdem die bisherigen Verdächtigen, die schon geprüft wurden.
        Eine automatische Suche mit Korrekturen hat schon stattgefunden; suche nach anderen Kandidaten.
        Vorgehen:
        1. Korrigiere offensichtliche Hörfehler im Kopf.
        2. Suche mit searchSongs nach drei bis sechs markanten, korrigierten Wörtern. \
        searchSongs durchsucht automatisch zusätzlich andere Ausschnitte des Textes.
        3. Prüfe die zwei besten neuen Treffer mit checkLyrics.
        4. Passt keiner (unter 50 %), suche einmal mit einem anderen Ausschnitt oder einer \
        anderen Korrektur.
        Nutze höchstens vier Werkzeugaufrufe. Erfinde keine Songs.
        """

    func start(locale: Locale) {
        stop()
        heard = ""
        heardAtLastRound = ""
        suspects = []
        solution = nil
        reasoning = nil
        log = []
        lyricsCache = [:]
        missingLyrics = []
        versionsChecked = []
        versionsPending = []
        corrections = []
        retries = 0

        switch SystemLanguageModel.default.availability {
        case .available:
            phase = .listening
            record(.listen, "Hört zu (\(LyricsFollower.shortName(of: locale.identifier)))")
            transcriber.start(locale: locale)
        case .unavailable(let reason):
            phase = .unavailable("Apple Intelligence ist nicht verfügbar (\(reason)).")
        }
    }

    func stop() {
        investigation?.cancel()
        investigation = nil
        transcriber.stop()
        if phase == .listening || phase == .investigating { phase = .idle }
    }

    /// Bei jedem neu erkannten Text aufrufen
    func transcriptChanged(_ text: String) {
        guard phase == .listening || phase == .investigating, text != heard, !text.isEmpty else { return }
        heard = text
        retries = 0
        // Bekannte Verdächtige sofort mit dem längeren Text neu bewerten – ohne KI
        rescoreSuspects()
        if solveIfConvincing() { return }
        // Läuft gerade keine Runde, direkt eine starten; sonst geht es danach weiter
        if investigation == nil { startRound() }
    }

    /// Fürs Protokoll; wird auch von den Werkzeugen aufgerufen
    func record(_ kind: LogEntry.Kind, _ text: String) {
        log.append(LogEntry(kind: kind, text: text))
    }

    /// Prüft einen Kandidaten gegen das bisher Gehörte und merkt ihn sich als Verdächtigen.
    /// nil, wenn kein Songtext gefunden wurde. Wird vom Werkzeug checkLyrics aufgerufen.
    func check(title: String, artist: String, popularity: Int = 0) async -> Int? {
        let key = Self.key(title, artist)
        if lyricsCache[key] == nil, !missingLyrics.contains(key) {
            let loader = LyricsLoader()
            await loader.load(title: title, artist: artist)
            if let lines = loader.lyrics?.lines {
                lyricsCache[key] = lines
            } else {
                missingLyrics.insert(key)
            }
        }
        guard let lines = lyricsCache[key] else { return nil }

        let score = Self.overlap(of: heard, with: lines)
        if let index = suspects.firstIndex(where: { $0.id == key }) {
            suspects[index].score = score
        } else {
            suspects.append(Suspect(title: title, artist: artist, score: score, popularity: popularity))
        }
        sortSuspects()
        return score
    }

    // MARK: Runden

    private func startRound() {
        guard phase != .solved, Self.words(heard).count >= Self.minimumWords else { return }
        heardAtLastRound = heard
        phase = .investigating
        record(.listen, "Neue Runde mit \(Self.words(heard).count) Wörtern")

        // Das lokale Modell hat ein kleines Gedächtnis: nur die letzten 60 Wörter mitgeben
        let excerpt = Self.words(heard).suffix(60).joined(separator: " ")

        investigation = Task {
            // Schritt 1 – Deuten: mögliche richtige Fassungen der gehörten Zeile
            corrections = await Self.interpret(Self.words(heard).suffix(14).joined(separator: " "))
            guard !Task.isCancelled else { return }
            if !corrections.isEmpty {
                record(.listen, "Deutet: " + corrections.map { "„\($0)“" }.joined(separator: " · "))
            }
            let correctionHints = corrections.isEmpty
                ? ""
                : "Mögliche richtige Fassungen: " + corrections.joined(separator: " | ") + ". "

            // Schritt 2 – Breite Suche (fester Code): läuft immer, auch wenn die KI später abbricht
            await SearchSongsTool(agent: self).run(query: nil)
            guard !Task.isCancelled, phase != .solved else { return }

            // Schritt 3 – Ermitteln (Agent): nur wenn noch nichts überzeugt, sucht die KI selbst weiter
            let session = LanguageModelSession(
                tools: [SearchSongsTool(agent: self), CheckLyricsTool(agent: self)],
                instructions: Self.instructions
            )
            // Verdächtige erst jetzt zusammenfassen: Schritt 2 hat eventuell neue geprüft
            let briefing = suspects.isEmpty
                ? "Bisher keine Verdächtigen."
                : "Bereits geprüfte Verdächtige (passen noch nicht gut genug): "
                    + suspects.prefix(4).map { "\($0.title) – \($0.artist) (\($0.score) %)" }.joined(separator: "; ")
            do {
                let response = try await session.respond(
                    to: "Gesungener Text bisher: „\(excerpt)“. \(correctionHints)\(briefing) "
                        + "Welcher Song ist das? Antworte am Ende in ein, zwei Sätzen auf Deutsch."
                )
                guard !Task.isCancelled else { return }
                reasoning = response.content
            } catch {
                guard !Task.isCancelled else { return }
                record(.problem, "Runde abgebrochen: \(Self.describe(error))")
            }
            finishRound()
        }
    }

    private func finishRound() {
        investigation = nil
        if solveIfConvincing() { return }
        if let best = suspects.first {
            record(.verdict, "Bester Verdacht: \(best.title) (\(best.score) %), ermittelt weiter")
        }
        phase = .listening
        // Sind während der Runde neue Wörter dazugekommen, direkt weitermachen.
        // Sonst noch ein, zwei Nachversuche: das Deuten fällt jedes Mal etwas anders aus.
        if heard != heardAtLastRound {
            startRound()
        } else if retries < Self.maximumRetries {
            retries += 1
            record(.listen, "Nachversuch \(retries) mit neuer Deutung")
            startRound()
        }
    }

    /// Verständliche Fehlermeldung für die häufigsten Fehler des Sprachmodells
    private static func describe(_ error: Error) -> String {
        guard let error = error as? LanguageModelSession.GenerationError else { return error.localizedDescription }
        switch error {
        case .exceededContextWindowSize: return "zu viel Text für das Gedächtnis des Modells"
        case .guardrailViolation: return "Apples Sicherheitsfilter hat die Anfrage blockiert"
        case .rateLimited: return "zu viele Anfragen kurz hintereinander"
        case .concurrentRequests: return "Modell ist noch mit einer anderen Anfrage beschäftigt"
        default: return String(describing: error)
        }
    }

    /// Lässt die KI drei korrigierte Fassungen der gehörten Zeile vorschlagen
    private static func interpret(_ text: String) async -> [String] {
        let session = LanguageModelSession(instructions: interpreterInstructions)
        let reply = try? await session.respond(to: "Gehört: „\(text)“", generating: Corrections.self)
        return reply?.content.versions.filter { !$0.isEmpty } ?? []
    }

    // MARK: Bewertung

    private func rescoreSuspects() {
        guard !suspects.isEmpty else { return }
        for index in suspects.indices {
            if let lines = lyricsCache[suspects[index].id] {
                suspects[index].score = Self.overlap(of: heard, with: lines)
            }
        }
        sortSuspects()
    }

    /// Beste Übereinstimmung zuerst; bei Gleichstand der bekanntere Song (Original vor Cover)
    private func sortSuspects() {
        suspects.sort { ($0.score, $0.popularity) > ($1.score, $1.popularity) }
    }

    /// Fall gelöst, wenn der beste Verdächtige genug passt und genug gesungen wurde
    /// (auch vom Such-Werkzeug aufgerufen, sobald es Treffer selbst geprüft hat)
    @discardableResult
    func solveIfConvincing() -> Bool {
        guard phase != .solved, Self.words(heard).count >= Self.minimumWordsToSolve,
              let best = suspects.first, best.score >= Self.solvedScore else { return false }

        // Zwei verschiedene Songs fast gleichauf: lieber weiter zuhören, als zu raten
        let title = Self.cleanTitle(best.title)
        if best.score < 100,
           let rival = suspects.dropFirst().first(where: { Self.cleanTitle($0.title) != title }),
           rival.score >= best.score - 10 {
            return false
        }

        // Unter 100 % kann es die falsche Version sein (z. B. ein Cover mit leicht anderem Text
        // statt des Originals): Vor dem Lösen erst weitere Versionen desselben Titels prüfen.
        if best.score < 100, !versionsChecked.contains(title) {
            if !versionsPending.contains(title) {
                versionsPending.insert(title)
                Task {
                    await checkOtherVersions(of: best)
                    versionsPending.remove(title)
                    versionsChecked.insert(title)
                    solveIfConvincing()
                }
            }
            return false
        }

        solution = best
        phase = .solved
        record(.verdict, "Gelöst: \(best.title) – \(best.artist) (\(best.score) %)")
        investigation?.cancel()
        investigation = nil
        transcriber.stop()
        return true
    }

    /// Sucht bei Genius nach dem Titel und prüft bis zu drei andere Versionen davon
    private func checkOtherVersions(of suspect: Suspect) async {
        guard let token = SongFinder.token() else { return }
        let title = Self.cleanTitle(suspect.title)
        let versions = ((try? await SongFinder.searchGenius(title, token: token)) ?? [])
            .filter { Self.cleanTitle($0.title) == title && $0.artist.lowercased() != suspect.artist.lowercased() }
            .prefix(3)
        guard !versions.isEmpty else { return }
        record(.search, "Prüft weitere Versionen von „\(suspect.title)“")
        for version in versions {
            if let score = await check(title: version.title, artist: version.artist, popularity: version.popularity) {
                record(.check, "\(version.title) – \(version.artist) → \(score) %")
            }
        }
    }

    /// „I’ll Be There (Remastered)“ → „i'll be there“: ohne Klammerzusätze, Apostrophe vereinheitlicht
    nonisolated static func cleanTitle(_ title: String) -> String {
        title.replacingOccurrences(of: #"\s*[\(\[].*?[\)\]]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "’", with: "'")
            .lowercased()
            .trimmingCharacters(in: .whitespaces)
    }

    /// Suchbegriffe für die breite Suche: der Begriff der KI, die korrigierten Fassungen vom
    /// Deuten, dazu Ausschnitte des Gehörten (je 5 Wörter, um 3 versetzt)
    func searchQueries(including agentQuery: String?) -> [String] {
        let fixed = [agentQuery].compactMap { $0 }
            + corrections.prefix(3).map { Self.words($0).suffix(8).joined(separator: " ") }
            // Die markantesten gesungenen Wörter als Wortliste – findet Songs auch aus Bruchstücken
            + [Keywords.searchQuery(from: Array(Self.words(heard).suffix(Self.comparedWords)))].compactMap { $0 }
        var windows: [String] = []
        let sung = Array(Self.words(heard).suffix(Self.comparedWords))
        if sung.count >= 3 {
            for start in stride(from: 0, to: sung.count - 2, by: 3) {
                windows.append(sung[start..<min(start + 5, sung.count)].joined(separator: " "))
            }
        }
        // Doppelte raus; höchstens sieben Suchen: Begriff der KI, Deutungen, dann Ausschnitte vom
        // Anfang, aus der Mitte und vom Ende des Gehörten (es können Passagen aus verschiedenen
        // Stellen des Songs sein)
        var seen = Set<String>()
        let unique = { (list: [String]) in list.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted } }
        return unique(fixed) + Self.spread(unique(windows), count: 3)
    }

    /// Bis zu `count` Einträge gleichmäßig verteilt: erster, mittlerer, letzter …
    private static func spread(_ list: [String], count: Int) -> [String] {
        guard list.count > count, count > 1 else { return list }
        return (0..<count).map { list[$0 * (list.count - 1) / (count - 1)] }
    }

    /// Wie gut passt das Gesungene zum Songtext (0–100 %)? Zwei Spuren, der bessere Wert zählt:
    /// zusammenhängende Passagen (unten) und markante Einzelwörter (siehe Keywords, höchstens 80 %).
    ///
    /// Passagen in zwei Stufen:
    ///
    /// 1. Passagen finden: die längsten Stücke des Gesangs, die irgendwo im Songtext wiederzufinden
    ///    sind – in beliebiger Reihenfolge. Pro Stück ist ein Fehler erlaubt (falsch verstandenes,
    ///    zusätzliches oder fehlendes Wort), gleich klingende Wörter („any“ / „Annie“) zählen fast voll.
    /// 2. Bewerten: Grundwert ist der Anteil der gesungenen Wörter, die in solchen Passagen
    ///    (ab drei Treffern) stehen – ein falsches Wort kostet also nur sich selbst.
    ///    Beweis-Regel: zwei Passagen mit je mindestens vier Treffern, oder eine mit mindestens
    ///    sieben, stehen so nur in diesem Song → 100 %.
    static func overlap(of transcript: String, with lines: [String]) -> Int {
        let sung = Array(words(transcript).suffix(comparedWords))
        // Über Zeilengrenzen hinweg, denn gesungen wird ja auch durchgehend
        let lyrics = words(lines.joined(separator: " "))
        guard sung.count >= 3, !lyrics.isEmpty else { return 0 }

        let passages = findPassages(sung: sung, lyrics: lyrics)

        // Beweis-Regel: sich nicht überschneidende starke Passagen zählen
        var used = Set<Int>()
        var strong: [Passage] = []
        for passage in passages.sorted(by: { $0.hits > $1.hits }) where passage.hits >= 4 {
            if passage.sungIndices.isDisjoint(with: used) {
                strong.append(passage)
                used.formUnion(passage.sungIndices)
            }
        }
        if strong.count >= 2 || (strong.first?.hits ?? 0) >= 7 { return 100 }

        // Grundwert: Anteil der Wörter, die in einer Passage mit mindestens drei Treffern stehen
        var credit = Array(repeating: 0.0, count: sung.count)
        for passage in passages where passage.hits >= 3 {
            for (index, weight) in passage.matched { credit[index] = max(credit[index], weight) }
        }
        let passageScore = Int(credit.reduce(0, +) * 100 / Double(sung.count))

        // Wort-Spur: markante Einzelwörter, egal in welcher Reihenfolge (siehe Keywords)
        return max(passageScore, Keywords.score(sung: sung, lyrics: lyrics))
    }

    /// Ein Stück des Gesangs, das im Songtext wiedergefunden wurde
    private struct Passage {
        /// Gesungene Wörter (Position), die getroffen wurden, mit Gewicht (exakt 1, gleich klingend 0,9)
        var matched: [Int: Double] = [:]
        var hits: Int { matched.count }
        var sungIndices: Set<Int> { Set(matched.keys) }
    }

    /// Von jeder Stelle des Gesangs aus die längste passende Stelle im Songtext suchen
    private static func findPassages(sung: [String], lyrics: [String]) -> [Passage] {
        var passages: [Passage] = []
        for start in sung.indices {
            var best: Passage?
            for lyricStart in lyrics.indices where similarity(sung[start], lyrics[lyricStart]) > 0 {
                let passage = extend(sung: sung, from: start, lyrics: lyrics, from: lyricStart)
                if passage.hits > (best?.hits ?? 0) { best = passage }
            }
            if let best, best.hits >= 3 { passages.append(best) }
        }
        return passages
    }

    /// Verlängert ein Stück, solange Gesang und Songtext übereinstimmen. Ein Fehler ist erlaubt:
    /// ein falsches Wort, ein zusätzliches im Gesang oder ein fehlendes aus dem Songtext.
    private static func extend(sung: [String], from sungStart: Int, lyrics: [String], from lyricStart: Int) -> Passage {
        var passage = Passage()
        var i = sungStart, j = lyricStart
        var errorUsed = false
        while i < sung.count, j < lyrics.count {
            let weight = similarity(sung[i], lyrics[j])
            if weight > 0 {
                passage.matched[i] = weight
                i += 1
                j += 1
                continue
            }
            guard !errorUsed else { break }
            errorUsed = true
            // Welcher Fehler passt? Entscheidend ist, dass es danach wieder übereinstimmt
            if i + 1 < sung.count, j + 1 < lyrics.count, similarity(sung[i + 1], lyrics[j + 1]) > 0 {
                i += 1; j += 1 // falsch verstandenes Wort
            } else if i + 1 < sung.count, similarity(sung[i + 1], lyrics[j]) > 0 {
                i += 1         // zusätzliches Wort im Gesang
            } else if j + 1 < lyrics.count, similarity(sung[i], lyrics[j + 1]) > 0 {
                j += 1         // Wort aus dem Songtext nicht erkannt
            } else {
                break
            }
        }
        return passage
    }

    /// 1 = gleiches Wort, 0,9 = klingt gleich („any“ / „annie“), 0 = verschieden
    private static func similarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        if max(a.count, b.count) >= 4, LyricsFollower.phoneticKey(a) == LyricsFollower.phoneticKey(b) { return 0.9 }
        return 0
    }

    private static func words(_ text: String) -> [String] {
        LyricsFollower.words(text)
    }

    nonisolated static func key(_ title: String, _ artist: String) -> String {
        "\(title.lowercased())|\(artist.lowercased())"
    }
}
