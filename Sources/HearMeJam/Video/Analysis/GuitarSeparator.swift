import AVFoundation
import Foundation

/// Trennt die Gitarre von der Band, bevor die Töne erkannt werden – sonst hört die Tonerkennung
/// Gesang, Bass und Keyboard mit und zeigt viel zu viele Noten. Das macht **Demucs** (Open Source
/// von Meta) mit dem Modell htdemucs_6s, über `Resources/separate_guitar.py`.
///
/// Demucs liegt mit PyTorch in `Tools/demucs` im Projektordner (`setup-guitar.sh`), nicht in der App
/// (gut 1 GB). `build.sh` schreibt den Pfad zu `Tools` in die App.
enum GuitarSeparator {
    /// Ist Demucs eingerichtet?
    static var isAvailable: Bool { tool != nil }

    private static var tool: ToolRunner.Tool? {
        guard let folder = ToolRunner.toolsFolder?.appendingPathComponent("demucs"),
              let script = Bundle.main.url(forResource: "separate_guitar", withExtension: "py") else { return nil }
        let models = folder.appendingPathComponent("models")
        guard FileManager.default.fileExists(atPath: models.path) else { return nil }
        return ToolRunner.python(in: folder, script: [script.path, folder.appendingPathComponent("packages").path],
                                 environment: ["TORCH_HOME": models.path, "PYTORCH_ENABLE_MPS_FALLBACK": "1"])
    }

    /// Die Gitarrenspur von `video` als WAV-Datei (im Video-Ordner, wird mit ihm gelöscht)
    static func separate(_ video: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        guard let tool else { throw VideoError.message("Die Gitarren-Trennung ist nicht eingerichtet (setup-guitar.sh)") }
        let folder = try VideoSource.folder()
        let mix = folder.appendingPathComponent("mix.wav")
        let guitar = folder.appendingPathComponent("gitarre.wav")
        try? FileManager.default.removeItem(at: guitar)
        try await writeWAV(of: video, to: mix)
        defer { try? FileManager.default.removeItem(at: mix) }
        try await ToolRunner.run(tool, [mix.path, guitar.path], name: "Demucs") { progress(Double($0) / 100) }
        guard FileManager.default.fileExists(atPath: guitar.path) else {
            throw VideoError.message("Die Gitarren-Trennung hat nichts geliefert")
        }
        return guitar
    }

    /// Ton des Videos als WAV (16 Bit, Stereo, 44,1 kHz) – so erwartet ihn Demucs
    static func writeWAV(of video: URL, to target: URL) async throws {
        let asset = AVURLAsset(url: video)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw VideoError.message("Das Video hat keine Tonspur")
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 2,
        ])
        reader.add(output)
        guard reader.startReading() else { throw VideoError.message("Der Ton lässt sich nicht lesen") }

        var audio = Data()
        while let buffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            var chunk = Data(count: length)
            chunk.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
            audio.append(chunk)
        }
        if reader.status == .failed { throw reader.error ?? VideoError.message("Der Ton lässt sich nicht lesen") }

        // WAV-Kopf: 44 Bytes, danach die Samples
        func bytes<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        var file = Data("RIFF".utf8) + bytes(UInt32(36 + audio.count)) + Data("WAVEfmt ".utf8)
        file += bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(2)) + bytes(UInt32(44100))
        file += bytes(UInt32(44100 * 4)) + bytes(UInt16(4)) + bytes(UInt16(16))
        file += Data("data".utf8) + bytes(UInt32(audio.count)) + audio
        try file.write(to: target)
    }
}
