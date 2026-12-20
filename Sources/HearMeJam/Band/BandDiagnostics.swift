import AVFoundation

/// Mitschnitt einer BAND-Sitzung zum Nachvollziehen: der Ton vom Mikrofon und ein Protokoll, was
/// die Band erkannt und entschieden hat (jeder Anschlag, das Tempo, der Beat, die Latenz).
/// Wird beim Stoppen gespeichert (`band-sitzung.wav` / `.txt` im App-Ordner) und wie die anderen
/// Aufnahmen beim Beenden der App gelöscht.
struct BandDiagnostics {
    /// Höchstens so viele Sekunden Ton (der Anfang zählt: Einzählen und Zuhören)
    private static let maximumSeconds = 120.0

    private var samples: [Float] = []
    private var sampleRate = 48_000.0
    private(set) var lines: [String] = []
    /// Zeitpunkt des ersten Samples; Zeiten im Protokoll sind Sekunden ab hier
    private var start: Double?

    init() {}

    mutating func record(_ buffer: UnsafeBufferPointer<Float>, sampleRate: Double, at time: Double) {
        if start == nil {
            start = time
            self.sampleRate = sampleRate
        }
        guard Double(samples.count) < Self.maximumSeconds * sampleRate else { return }
        samples.append(contentsOf: buffer)
    }

    mutating func log(_ time: Double, _ text: String) {
        let seconds = time - (start ?? time)
        lines.append(String(format: "%7.3f  ", seconds) + text)
    }

    /// Ton und Protokoll speichern (überschreibt die vorige Sitzung)
    func save() {
        guard !samples.isEmpty, let folder = try? AudioRecorder.storageFolder() else { return }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent("band-sitzung.txt"),
                                                  atomically: true, encoding: .utf8)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate,
                                       AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16]
        let url = folder.appendingPathComponent("band-sitzung.wav")
        try? FileManager.default.removeItem(at: url)
        if let file = try? AVAudioFile(forWriting: url, settings: settings) {
            try? file.write(from: buffer)
        }
    }
}
