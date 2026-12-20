import Foundation

/// Lädt Songtexte (ohne Account oder Token) aus den freien Datenbanken LRCLIB (lrclib.net) und
/// lyrics.ovh. Seiten, die das Abrufen durch Apps untersagen, werden bewusst nicht genutzt.
@MainActor
final class LyricsLoader: ObservableObject {
    enum State: Equatable {
        case loading, loaded, notFound
        case failed(String)
    }

    struct Lyrics: Equatable {
        let album: String?
        let duration: TimeInterval?
        let lines: [String]
        var source = "LRCLIB.NET"
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var lyrics: Lyrics?

    func load(title: String, artist: String) async {
        state = .loading
        lyrics = nil
        let title = Self.clean(title)
        let artist = Self.clean(artist)

        // Quellen nacheinander probieren; fällt eine aus, geht es mit der nächsten weiter
        let sources: [() async throws -> Lyrics?] = [
            { try await Self.lrclib(["track_name": title, "artist_name": artist]) },
            { try await Self.lrclib(["q": "\(title) \(artist)"]) },
            { try await Self.lyricsOvh(title: title, artist: Self.mainArtist(artist)) },
        ]
        var reachedAnySource = false
        for source in sources {
            if Task.isCancelled { return }
            do {
                if let found = try await Self.withRetry(source) {
                    lyrics = found
                    state = .loaded
                    return
                }
                reachedAnySource = true
            } catch {
                continue
            }
        }
        state = reachedAnySource
            ? .notFound
            : .failed("Keine Songtext-Quelle erreichbar. Internetverbindung prüfen.")
    }

    // MARK: Quellen

    private static func lrclib(_ parameters: [String: String]) async throws -> Lyrics? {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, _) = try await URLSession.shared.data(for: request(components.url!, timeout: 10))
        let results = try JSONDecoder().decode([LrclibResult].self, from: data)
        guard let hit = results.first(where: { !($0.plainLyrics ?? "").isEmpty }),
              let text = hit.plainLyrics else { return nil }
        return Lyrics(album: hit.albumName, duration: hit.duration, lines: text.components(separatedBy: .newlines))
    }

    private static func lyricsOvh(title: String, artist: String) async throws -> Lyrics? {
        let pathPart = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        guard let artistPath = artist.addingPercentEncoding(withAllowedCharacters: pathPart),
              let titlePath = title.addingPercentEncoding(withAllowedCharacters: pathPart),
              let url = URL(string: "https://api.lyrics.ovh/v1/\(artistPath)/\(titlePath)") else { return nil }

        // lyrics.ovh ist manchmal langsam, daher etwas mehr Zeit
        let (data, response) = try await URLSession.shared.data(for: request(url, timeout: 15))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil } // Song unbekannt
        guard status == 200 else { throw URLError(.badServerResponse) }

        guard let text = try JSONDecoder().decode(OvhResult.self, from: data).lyrics, !text.isEmpty else { return nil }
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        // Manche Einträge beginnen mit einer französischen Überschrift statt mit dem Text
        if lines.first?.hasPrefix("Paroles de la chanson") == true { lines.removeFirst() }
        return Lyrics(album: nil, duration: nil, lines: lines, source: "LYRICS.OVH")
    }

    private struct LrclibResult: Decodable {
        let albumName: String?
        let duration: Double?
        let plainLyrics: String?
    }

    private struct OvhResult: Decodable {
        let lyrics: String?
    }

    // MARK: Hilfsfunktionen

    private static func request(_ url: URL, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        // LRCLIB bittet darum, dass sich Apps per User-Agent zu erkennen geben
        request.setValue("HearMeJam/1.0 (macOS app; https://github.com/brayzm8/HearMeJam)", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// Bei Netzwerkfehlern (z. B. Zeitüberschreitung) einmal neu versuchen
    private static func withRetry(_ attempt: () async throws -> Lyrics?) async throws -> Lyrics? {
        do {
            return try await attempt()
        } catch {
            return try await attempt()
        }
    }

    /// „Song (Remastered 2011)“ → „Song“, „Artist (Ft. X)“ → „Artist“
    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s*[\(\[].*?[\)\]]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// „Artist A & Artist B“ → „Artist A“ (lyrics.ovh findet sonst nichts)
    private static func mainArtist(_ artist: String) -> String {
        let separators = [" & ", ", ", " feat. ", " feat ", " ft. ", " x ", " und "]
        var result = artist
        for separator in separators {
            if let range = result.range(of: separator, options: .caseInsensitive) {
                result = String(result[..<range.lowerBound])
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }
}
