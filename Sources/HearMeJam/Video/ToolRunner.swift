import Foundation

/// Startet ein Hilfsprogramm aus `Tools/` (yt-dlp, Demucs), liest seinen Fortschritt mit
/// („45%“ in der Ausgabe) und meldet Fehler verständlich.
enum ToolRunner {
    /// Wie ein Hilfsprogramm gestartet wird: Programm und was vor die eigentlichen Angaben gehört
    struct Tool {
        let executable: URL
        let prefix: [String]
        var environment: [String: String] = [:]
    }

    /// Ordner `Tools` im Projektordner; `build.sh` schreibt den Pfad in die App
    static var toolsFolder: URL? {
        guard let file = Bundle.main.url(forResource: "tools-path", withExtension: "txt"),
              let path = try? String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
              FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// Python-Werkzeug in `folder`: die Pakete liegen in `folder`/`packages` (oder direkt in `folder`),
    /// das passende Python steht in `python-path.txt`. -I: nichts von außen einmischen,
    /// -B: keine .pyc-Dateien schreiben.
    static func python(in folder: URL, script: [String], environment: [String: String] = [:]) -> Tool? {
        guard let python = try? String(contentsOf: folder.appendingPathComponent("python-path.txt"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
              FileManager.default.isExecutableFile(atPath: python) else { return nil }
        return Tool(executable: URL(fileURLWithPath: python), prefix: ["-I", "-B"] + script, environment: environment)
    }

    /// Ausführen; `progress` bekommt die Prozente aus der Ausgabe
    static func run(_ tool: Tool, _ arguments: [String], name: String,
                    progress: @escaping @Sendable (Int) -> Void) async throws {
        let process = Process()
        process.executableURL = tool.executable
        process.arguments = tool.prefix + arguments
        // Damit die Werkzeuge ihre Helfer (ffmpeg, node, deno) finden
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (environment["PATH"] ?? "")
        environment.merge(tool.environment) { $1 }
        process.environment = environment

        let output = Pipe(), errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        let messages = Collector()
        // Beide Leitungen laufend lesen – sonst laufen sie voll und das Programm bleibt hängen
        for pipe in [output, errors] {
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if pipe === errors { messages.append(data) }
                guard let text = String(data: data, encoding: .utf8) else { return }
                // „[download]  45.3% of …“ (yt-dlp) oder „ 45%|████“ (Demucs)
                let matches = text.matches(of: #/(\d+(?:\.\d+)?)%/#)
                if let last = matches.last, let percent = Double(last.output.1) { progress(Int(percent)) }
            }
        }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { process in
                    output.fileHandleForReading.readabilityHandler = nil
                    errors.fileHandleForReading.readabilityHandler = nil
                    if process.terminationStatus == 0 {
                        continuation.resume()
                    } else {
                        let lines = messages.text.split(separator: "\n")
                        let last = lines.last { $0.contains("ERROR") || $0.contains("Error") } ?? lines.last ?? "unbekannter Fehler"
                        continuation.resume(throwing: VideoError.message("\(name): \(last.replacingOccurrences(of: "ERROR: ", with: ""))"))
                    }
                }
                do { try process.run() } catch { continuation.resume(throwing: error) }
            }
        } onCancel: {
            process.terminate()
        }
    }
}

/// Sammelt die Fehlerausgabe (wird von einem anderen Thread befüllt)
private final class Collector: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        lock.lock(); data.append(chunk); lock.unlock()
    }

    var text: String {
        lock.lock(); defer { lock.unlock() }
        return String(data: data, encoding: .utf8) ?? ""
    }
}
