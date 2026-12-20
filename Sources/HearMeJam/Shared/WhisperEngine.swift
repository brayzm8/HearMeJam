import Foundation
@preconcurrency import WhisperKit // WhisperKit ist noch nicht für Swifts Thread-Prüfung markiert

/// Whisper-Spracherkennung (OpenAI Whisper über WhisperKit), lokal auf dem Mac.
/// Robust auch dann, wenn Musik dabei ist (z. B. Gesang mit Gitarre).
/// Das Modell (large-v3, ca. 1,5 GB) wird einmalig heruntergeladen, liegt danach unter
/// ~/Library/Application Support/HearMeJam/Whisper und wird für die ganze App geteilt.
actor WhisperEngine {
    static let shared = WhisperEngine()

    /// Das geladene Modell; bleibt immer innerhalb dieses Actors
    private var pipe: WhisperKit?
    private var loading: Task<Void, Error>?

    var isReady: Bool { pipe != nil }

    /// Modell laden (beim allerersten Mal herunterladen); mehrfache Aufrufe warten auf denselben Ladevorgang
    func prepare() async throws {
        if pipe != nil { return }
        if let loading { return try await loading.value }
        let task = Task { try await self.load() }
        loading = task
        defer { loading = nil }
        try await task.value
    }

    private func load() async throws {
        let folder = try AudioRecorder.storageFolder("Whisper")
        let pipe = try await WhisperKit(WhisperKitConfig(downloadBase: folder, verbose: false, logLevel: .error))
        // Aufwärmen: Die erste Erkennung optimiert das Modell für den Chip und dauert deutlich länger
        // (bis ~20 s). Das soll beim Laden passieren, nicht bei der ersten Aufnahme.
        _ = try? await pipe.transcribe(audioArray: [Float](repeating: 0, count: 16_000))
        self.pipe = pipe
    }

    /// Erkennt den Text in `samples` (16 kHz, Mono). `language` z. B. "de" oder "en"
    func transcribe(_ samples: [Float], language: String?) async throws -> String {
        try await prepare()
        guard let pipe else { return "" }
        let options = DecodingOptions(
            language: language,
            temperatureFallbackCount: 2, // weniger Wiederholungsversuche, damit es live bleibt
            skipSpecialTokens: true,
            withoutTimestamps: true,
            suppressBlank: true
        )
        let results = try await pipe.transcribe(audioArray: samples, decodeOptions: options)
        return Self.clean(results.map(\.text).joined(separator: " "))
    }

    /// Whisper schreibt bei Musik oft Hinweise wie „[Musik]“, „(Gitarre)“ oder „♪“ – die gehören nicht zum Gesang
    static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: #"\[[^\]]*\]|\([^)]*\)|\*[^*]*\*|♪|♫"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}
