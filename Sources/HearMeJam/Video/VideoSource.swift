import Foundation

/// Macht aus dem, was im Link-Feld steht, eine Videodatei auf dem Mac:
/// - eine Datei auf dem Mac (Pfad oder hineingezogen) wird direkt genommen
/// - ein direkter Link auf eine Video- oder Tondatei (…/song.mp4) wird heruntergeladen
/// - Links von YouTube & Co. lädt das Programm **yt-dlp** (einrichten mit `setup-youtube.sh`)
///
/// Heruntergeladene Videos liegen nur vorübergehend in `Application Support/HearMeJam/Video`
/// und werden beim Start und Beenden der App gelöscht.
enum VideoSource {
    static let playableExtensions = ["mp4", "mov", "m4v", "m4a", "mp3", "wav", "aac", "aiff"]

    /// Ordner für heruntergeladene Videos
    static func folder() throws -> URL {
        try AudioRecorder.storageFolder("Video")
    }

    static func deleteAll() {
        guard let folder = try? folder(),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for file in files { try? FileManager.default.removeItem(at: file) }
    }

    /// yt-dlp. Zuerst die Kopie in der App: `setup-youtube.sh` legt yt-dlp in den Projektordner
    /// (`Tools/yt-dlp`), `build.sh` packt es in die App – nichts wird global installiert.
    /// Sonst ein schon vorhandenes yt-dlp (Homebrew, pip).
    static var ytDlp: ToolRunner.Tool? {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("yt-dlp"),
           let tool = ToolRunner.python(in: bundled, script: [
               "-c", "import sys; sys.path.insert(0, sys.argv.pop(1)); from yt_dlp import main; main()", bundled.path,
           ]) {
            return tool
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp", "\(home)/.local/bin/yt-dlp"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { ToolRunner.Tool(executable: URL(fileURLWithPath: $0), prefix: []) }
    }

    /// yt-dlp braucht für YouTube ein JavaScript-Programm. Deno findet es selbst, Node.js muss man ihm nennen.
    private static var javaScriptRuntime: [String] {
        if ["/opt/homebrew/bin/deno", "/usr/local/bin/deno"].contains(where: FileManager.default.isExecutableFile) { return [] }
        guard let node = ["/opt/homebrew/bin/node", "/usr/local/bin/node"].first(where: FileManager.default.isExecutableFile)
        else { return [] }
        return ["--js-runtimes", "node:\(node)"]
    }

    /// ffmpeg brauchen wir nicht, aber mit ffmpeg kann yt-dlp Bild und Ton in besserer Qualität zusammenfügen
    private static var hasFFmpeg: Bool {
        ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].contains { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Text aus dem Link-Feld → Videodatei. `status` bekommt Zwischenstände wie „LÄDT 45 %“.
    static func resolve(_ text: String, status: @escaping @Sendable (String) -> Void) async throws -> URL {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
        guard !input.isEmpty else { throw VideoError.message("Bitte einen Link einfügen") }

        // Datei auf dem Mac
        if input.hasPrefix("/") || input.hasPrefix("~") || input.hasPrefix("file://") {
            let url = input.hasPrefix("file://") ? URL(string: input) : URL(fileURLWithPath: (input as NSString).expandingTildeInPath)
            guard let url, FileManager.default.fileExists(atPath: url.path) else {
                throw VideoError.message("Diese Datei gibt es nicht")
            }
            return url
        }

        guard let url = URL(string: input.hasPrefix("http") ? input : "https://\(input)"), url.host != nil else {
            throw VideoError.message("Das ist kein gültiger Link")
        }
        if playableExtensions.contains(url.pathExtension.lowercased()) {
            return try await download(url, status: status)
        }
        if let ytDlp {
            return try await loadWithYtDlp(url, tool: ytDlp, status: status)
        }
        // Vielleicht doch eine Datei ohne Endung im Link?
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        if let (_, response) = try? await URLSession.shared.data(for: request),
           let type = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type"),
           type.hasPrefix("video/") || type.hasPrefix("audio/") {
            return try await download(url, status: status)
        }
        throw VideoError.message("Für YouTube-Links einmal im Projektordner ./setup-youtube.sh und danach ./build.sh install ausführen (siehe README). Videodateien gehen immer: einfach hierher ziehen.")
    }

    /// Direkter Link auf eine Datei
    private static func download(_ url: URL, status: @escaping @Sendable (String) -> Void) async throws -> URL {
        status("LÄDT VIDEO …")
        let (temporary, response) = try await URLSession.shared.download(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw VideoError.message("Download fehlgeschlagen (Fehler \(http.statusCode))")
        }
        deleteAll()
        let name = url.lastPathComponent.isEmpty ? "video.mp4" : url.lastPathComponent
        let target = try folder().appendingPathComponent(name)
        try FileManager.default.moveItem(at: temporary, to: target)
        return target
    }

    /// YouTube & Co. über yt-dlp. Ohne ffmpeg nur Formate, in denen Bild und Ton schon zusammen stecken.
    private static func loadWithYtDlp(_ url: URL, tool: ToolRunner.Tool, status: @escaping @Sendable (String) -> Void) async throws -> URL {
        status("LÄDT VIDEO …")
        deleteAll()
        let folder = try folder()
        let format = hasFFmpeg ? "bv*[ext=mp4][height<=720]+ba[ext=m4a]/b[ext=mp4]/b" : "b[ext=mp4]/b"
        let arguments = ["-f", format, "--no-playlist", "--newline", "--windows-filenames", "--merge-output-format", "mp4"]
            + javaScriptRuntime
            + ["-o", folder.appendingPathComponent("%(title).80s.%(ext)s").path, url.absoluteString]
        try await ToolRunner.run(tool, arguments, name: "yt-dlp") { percent in status("LÄDT VIDEO \(percent) %") }

        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        guard let file = files.first(where: { playableExtensions.contains($0.pathExtension.lowercased()) }) else {
            throw VideoError.message("yt-dlp hat kein abspielbares Video geliefert")
        }
        return file
    }
}
