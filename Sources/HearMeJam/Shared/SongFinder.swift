import Foundation
import Security

/// Sucht anhand eines Textausschnitts passende Songs über die Genius-API (genius.com).
/// Braucht einen kostenlosen Access Token: aus dem Schlüsselbund (in der App eingegeben)
/// oder aus genius-token.txt, die build.sh mit in die App packt.
@MainActor
final class SongFinder: ObservableObject {
    struct Match: Identifiable, Equatable {
        let id: Int
        let title: String
        let artist: String
        let artworkURL: URL?
        /// Seitenaufrufe auf Genius – Maß für die Bekanntheit (Original vs. Cover)
        var popularity = 0
    }

    enum State: Equatable {
        case idle, searching, found, noMatch, needsToken
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var matches: [Match] = []
    @Published var selectedIndex = 0
    @Published private(set) var hasToken = SongFinder.token() != nil

    var selected: Match? {
        matches.indices.contains(selectedIndex) ? matches[selectedIndex] : nil
    }

    private static let tokenAccount = "genius-access-token"
    private var task: Task<Void, Never>?

    /// In der App eingegebener Token hat Vorrang vor dem mitgelieferten (auch vom Detektiv genutzt)
    static func token() -> String? {
        if let token = Keychain.read(tokenAccount) { return token }
        guard let url = Bundle.main.url(forResource: "genius-token", withExtension: "txt"),
              let token = try? String(contentsOf: url, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty else { return nil }
        return token
    }

    func setToken(_ token: String) {
        Keychain.save(token.trimmingCharacters(in: .whitespacesAndNewlines), for: Self.tokenAccount)
        hasToken = true
    }

    func removeToken() {
        Keychain.delete(Self.tokenAccount)
        hasToken = Self.token() != nil
    }

    func reset() {
        task?.cancel()
        state = .idle
        matches = []
        selectedIndex = 0
    }

    func search(_ text: String) {
        reset()
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        guard let token = Self.token() else {
            state = .needsToken
            return
        }

        state = .searching
        task = Task {
            do {
                // Erst mit dem ganzen Text suchen, sonst nur mit den letzten Wörtern
                // (die Spracherkennung liegt am Anfang öfter daneben)
                var found = try await Self.searchGenius(String(query.prefix(150)), token: token)
                let words = query.split(separator: " ")
                if found.isEmpty, words.count > 8 {
                    found = try await Self.searchGenius(words.suffix(8).joined(separator: " "), token: token)
                }
                guard !Task.isCancelled else { return }
                matches = Array(found.prefix(5))
                state = matches.isEmpty ? .noMatch : .found
            } catch SearchError.invalidToken {
                state = .failed("Genius-Token ungültig.")
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed("Suche fehlgeschlagen: \(error.localizedDescription)")
            }
        }
    }

    // MARK: Genius-API

    private enum SearchError: Error { case invalidToken }

    /// Genius-Suche, nach Beliebtheit sortiert (auch vom Detektiv genutzt)
    static func searchGenius(_ query: String, token: String) async throws -> [Match] {
        var components = URLComponents(string: "https://api.genius.com/search")!
        components.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "per_page", value: "20")]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 401 { throw SearchError.invalidToken }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let body = try decoder.decode(GeniusResponse.self, from: data)
        // Genius sortiert unbekannte Songs mit passendem Titel oft vor das bekannte Original.
        // Deshalb nach Seitenaufrufen sortieren (stabil, damit Genius' Reihenfolge sonst erhalten bleibt).
        return body.response.hits
            .filter { $0.type == "song" }
            // Genius' eigene Seiten (Release-Kalender, Übersetzungen …) sind keine Songs
            .filter { !($0.result.primaryArtist?.name ?? "").hasPrefix("Genius") }
            .enumerated()
            .sorted { a, b in
                let viewsA = a.element.result.stats?.pageviews ?? 0
                let viewsB = b.element.result.stats?.pageviews ?? 0
                return viewsA != viewsB ? viewsA > viewsB : a.offset < b.offset
            }
            .map(\.element)
            .map { hit in
                let song = hit.result
                return Match(id: song.id,
                             title: song.title,
                             artist: song.artistNames ?? song.primaryArtist?.name ?? "",
                             artworkURL: song.songArtImageThumbnailUrl.flatMap(URL.init(string:)),
                             popularity: song.stats?.pageviews ?? 0)
            }
    }

    private struct GeniusResponse: Decodable {
        struct Artist: Decodable { let name: String }
        struct Song: Decodable {
            let id: Int
            let title: String
            let artistNames: String?
            let primaryArtist: Artist?
            let songArtImageThumbnailUrl: String?
            let stats: Stats?
        }
        struct Stats: Decodable { let pageviews: Int? }
        struct Hit: Decodable {
            let type: String
            let result: Song
        }
        struct Body: Decodable { let hits: [Hit] }
        let response: Body
    }
}

/// Minimaler Zugriff auf den macOS-Schlüsselbund für Zugangsdaten
enum Keychain {
    private static let service = "de.patrick.HearMeJam"

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ value: String, for account: String) {
        delete(account)
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(value.utf8),
        ]
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
