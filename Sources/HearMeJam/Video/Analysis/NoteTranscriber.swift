import Accelerate
import AVFoundation
import CoreML
import Foundation

/// Ein erkannter Ton: wann er anfängt und aufhört, welche Tonhöhe (MIDI: 40 = tiefes E der Gitarre,
/// 64 = hohes E) und wie laut (0…1)
struct Note: Equatable {
    var start: Double
    var end: Double
    var pitch: Int
    var amplitude: Float
    /// Wie weit der Ton gerade von `pitch` abweicht, in Halbtönen, für jeden Frame ab `start`
    /// (86 pro Sekunde). Steigt die Kurve, wird die Saite gezogen (Bend) oder gerutscht (Slide).
    var bend: [Float] = []
    /// Um wie viel dB das helle Knacken (über 3 kHz) beim Einsetzen lauter wird. Plektrum oder
    /// Fingernagel knacken beim Anschlagen immer – auch wenn andere Saiten laut weiterklingen;
    /// bei Hammer-on, Pull-off und Slide kommt der neue Ton ohne dieses Knacken.
    var attack: Float = 0
}

/// Hört aus einer Aufnahme heraus, welche Töne gespielt werden – auch mehrere gleichzeitig (Akkorde).
/// Dafür nutzt es **Basic Pitch** von Spotify: ein kleines neuronales Netz (Open Source, auf Gitarre
/// trainiert), das für jeden 2-Sekunden-Abschnitt sagt, wie sicher welcher Ton gerade klingt und wo
/// einer angeschlagen wird. Daraus werden hier die einzelnen Töne gebaut – genau wie im Original
/// (`basic_pitch/note_creation.py`).
struct NoteTranscriber {
    // Werte aus Basic Pitch (constants.py)
    static let sampleRate = 22050.0
    private static let hop = 256
    private static let windowSamples = 43844          // 2 s minus ein Hop
    private static let framesPerWindow = 172
    private static let overlapFrames = 30              // Abschnitte überlappen sich um 30 Frames
    private static let pitches = 88                    // Klaviatur A0…C8
    private static let lowestPitch = 21                // MIDI-Nummer von A0
    /// Frames pro Sekunde (22050 / 256, ganzzahlig wie im Original)
    private static let framesPerSecond = 86.0

    // Schwellen (Voreinstellungen von Basic Pitch)
    private static let onsetThreshold: Float = 0.5
    private static let frameThreshold: Float = 0.3
    private static let minimumNoteFrames = 11          // ~128 ms
    private static let energyTolerance = 11

    private let model: MLModel

    init(modelURL: URL) throws {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        model = try MLModel(contentsOf: modelURL, configuration: configuration)
    }

    /// Das Modell liegt fertig übersetzt im App-Bundle (siehe build.sh)
    static func bundled() throws -> NoteTranscriber {
        guard let url = Bundle.main.url(forResource: "BasicPitch", withExtension: "mlmodelc") else {
            throw VideoError.message("Das Modell zur Tonerkennung fehlt im App-Bundle")
        }
        return try NoteTranscriber(modelURL: url)
    }

    /// Alle Töne in `samples` (mono, 22 050 Hz). `progress` bekommt Werte von 0 bis 1.
    func transcribe(_ samples: [Float], progress: (Double) -> Void = { _ in }) throws -> [Note] {
        let overlap = Self.overlapFrames * Self.hop
        let step = Self.windowSamples - overlap
        // Vorne einen halben Überlapp Stille, damit auch der Anfang mitten in einem Abschnitt liegt
        let padded = [Float](repeating: 0, count: overlap / 2) + samples
        let windowStarts = Array(stride(from: 0, to: padded.count, by: step))

        let keep = Self.overlapFrames / 2
        var frames: [[Float]] = []   // wie sicher jeder Ton klingt, je Frame 88 Werte
        var onsets: [[Float]] = []   // wie sicher er dort angeschlagen wird
        var contours: [[Float]] = [] // feine Tonhöhe in Drittel-Halbtönen (264 Stufen)
        let input = try MLMultiArray(shape: [1, NSNumber(value: Self.windowSamples), 1], dataType: .float32)

        for (index, start) in windowStarts.enumerated() {
            try Task.checkCancellation()
            let pointer = input.dataPointer.bindMemory(to: Float.self, capacity: Self.windowSamples)
            for i in 0..<Self.windowSamples {
                let source = start + i
                pointer[i] = source < padded.count ? padded[source] : 0
            }
            let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["input_2": input]))
            guard let note = output.featureValue(for: "Identity_1")?.multiArrayValue,
                  let onset = output.featureValue(for: "Identity_2")?.multiArrayValue,
                  let contour = output.featureValue(for: "Identity")?.multiArrayValue else {
                throw VideoError.message("Die Tonerkennung hat nichts geliefert")
            }
            // Ränder jedes Abschnitts weglassen, dort ist das Netz unsicher
            frames += Self.rows(note, from: keep, to: Self.framesPerWindow - keep)
            onsets += Self.rows(onset, from: keep, to: Self.framesPerWindow - keep)
            contours += Self.rows(contour, from: keep, to: Self.framesPerWindow - keep, width: Self.contourBins)
            progress(Double(index + 1) / Double(windowStarts.count))
        }

        let total = min(frames.count, Int((Double(samples.count) * Self.framesPerSecond / Self.sampleRate).rounded(.down)))
        frames.removeLast(frames.count - total)
        onsets.removeLast(onsets.count - total)
        contours.removeLast(contours.count - total)
        // Bei (fast) völliger Stille rät das Netz wild (alle Töne auf einmal) – dort gilt: nichts klingt
        for frame in 0..<total where Self.isSilent(samples, around: frame * Self.hop) {
            frames[frame] = [Float](repeating: 0, count: Self.pitches)
            onsets[frame] = [Float](repeating: 0, count: Self.pitches)
            contours[frame] = [Float](repeating: 0, count: Self.contourBins)
        }
        var levels = Self.levels(samples, frames: total)
        // Nie leiser als das übliche Grundrauschen der Aufnahme rechnen – sonst zählt nach völliger
        // Stille jedes winzige Geräusch als Anschlag
        if let floor = levels.sorted().dropFirst(levels.count / 10).first {
            levels = levels.map { max($0, floor) }
        }
        return Self.notes(frames: frames, onsets: onsets).map { note in
            var note = note
            let first = Self.frame(at: note.start), last = Self.frame(at: note.end)
            note.bend = Self.bend(of: note.pitch, frames: first..<max(first + 1, last), contours: contours)
            note.attack = Self.attack(at: first, levels: levels)
            return note
        }
    }

    /// Ist es um Sample `center` herum (±50 ms) leiser als −60 dB?
    private static func isSilent(_ samples: [Float], around center: Int) -> Bool {
        let low = max(0, center - 1100), high = min(samples.count, center + 1100)
        guard low < high else { return true }
        for index in low..<high where abs(samples[index]) > 0.001 { return false }
        return true
    }

    /// Zeilen `from..<to` eines Ergebnisses der Form [1, 172, width]
    private static func rows(_ array: MLMultiArray, from: Int, to: Int, width: Int = pitches) -> [[Float]] {
        let frameStride = array.strides[1].intValue, pitchStride = array.strides[2].intValue
        let pointer = array.dataPointer.bindMemory(to: Float.self, capacity: array.count)
        return (from..<to).map { frame in
            (0..<width).map { pointer[frame * frameStride + $0 * pitchStride] }
        }
    }

    // MARK: Tonhöhenverlauf und Anschlag

    /// Stufen der feinen Tonhöhe: 3 je Halbton, ab A0
    private static let contourBins = 264
    private static let binsPerSemitone = 3

    /// Frame zu einer Zeit (Umkehrung von `time(ofFrame:)`, auf einen Frame genau)
    private static func frame(at time: Double) -> Int {
        max(0, Int((time * sampleRate / Double(hop)).rounded()))
    }

    /// Abweichung von `pitch` in Halbtönen je Frame – wie get_pitch_bends in Basic Pitch:
    /// in jedem Frame die lauteste feine Tonhöhe bis gut 8 Halbtöne daneben, die nahen zählen mehr
    private static func bend(of pitch: Int, frames: Range<Int>, contours: [[Float]]) -> [Float] {
        let center = (pitch - lowestPitch) * binsPerSemitone
        let tolerance = 25
        return frames.compactMap { frame -> Float? in
            guard frame < contours.count else { return nil }
            var best = 0, bestValue: Float = -1
            for offset in -tolerance...tolerance {
                let bin = center + offset
                guard bin >= 0 && bin < contourBins else { continue }
                let weight = exp(-0.5 * pow(Float(offset) / 5, 2))
                let value = contours[frame][bin] * weight
                if value > bestValue { bestValue = value; best = offset }
            }
            return Float(best) / Float(binsPerSemitone)
        }
    }

    /// Lautstärke (dB) der hellen Anteile (3–9 kHz) je Frame – dort liegt das Knacken des Anschlags
    private static func levels(_ samples: [Float], frames: Int) -> [Float] {
        let size = 512
        let fft = vDSP.FFT(log2n: 9, radix: .radix2, ofType: DSPSplitComplex.self)!
        let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
        let binWidth = sampleRate / Double(size)
        let band = Int(3000 / binWidth)..<Int(9000 / binWidth)
        var frame = [Float](repeating: 0, count: size)
        var real = [Float](repeating: 0, count: size / 2), imaginary = [Float](repeating: 0, count: size / 2)
        var magnitudes = [Float](repeating: 0, count: size / 2)
        return (0..<frames).map { index in
            let start = index * hop - size / 2
            for offset in 0..<size {
                let source = start + offset
                frame[offset] = source >= 0 && source < samples.count ? samples[source] * window[offset] : 0
            }
            real.withUnsafeMutableBufferPointer { realPointer in
                imaginary.withUnsafeMutableBufferPointer { imaginaryPointer in
                    var split = DSPSplitComplex(realp: realPointer.baseAddress!, imagp: imaginaryPointer.baseAddress!)
                    frame.withUnsafeBufferPointer {
                        $0.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: size / 2) {
                            vDSP_ctoz($0, 2, &split, 1, vDSP_Length(size / 2))
                        }
                    }
                    fft.forward(input: split, output: &split)
                    vDSP.absolute(split, result: &magnitudes)
                }
            }
            var energy: Float = 0
            for bin in band { energy += magnitudes[bin] * magnitudes[bin] }
            return 10 * log10(energy + 1e-10)
        }
    }

    /// Wie viel lauter es um den Beginn eines Tons wird als kurz davor
    private static func attack(at frame: Int, levels: [Float]) -> Float {
        guard !levels.isEmpty else { return 0 }
        let before = levels[max(0, frame - 5)...max(0, min(levels.count - 1, frame - 1))].min() ?? -100
        let after = levels[min(levels.count - 1, frame)...min(levels.count - 1, frame + 3)].max() ?? -100
        return after - before
    }

    /// Zeitpunkt eines Frames in Sekunden (mit der kleinen Korrektur je Abschnitt aus dem Original)
    static func time(ofFrame frame: Int) -> Double {
        let windowOffset = Double(hop) / sampleRate * (Double(framesPerWindow) - Double(windowSamples) / Double(hop)) + 0.0018
        return Double(frame * hop) / sampleRate - windowOffset * Double(frame / framesPerWindow)
    }

    // MARK: Aus den Wahrscheinlichkeiten Töne bauen (wie output_to_notes_polyphonic)

    static func notes(frames: [[Float]], onsets givenOnsets: [[Float]]) -> [Note] {
        let count = frames.count
        guard count > 2 else { return [] }
        let onsets = inferredOnsets(onsets: givenOnsets, frames: frames)

        // Anschläge: Gipfel in der Zeit über der Schwelle, von hinten nach vorne abarbeiten
        var starts: [(frame: Int, pitch: Int)] = []
        for frame in 1..<(count - 1) {
            for pitch in 0..<Self.pitches {
                let value = onsets[frame][pitch]
                if value >= onsetThreshold, value > onsets[frame - 1][pitch], value > onsets[frame + 1][pitch] {
                    starts.append((frame, pitch))
                }
            }
        }
        starts.reverse()

        var remaining = frames
        var events: [(start: Int, end: Int, pitch: Int)] = []
        func clear(_ range: Range<Int>, around pitch: Int) {
            for frame in range {
                remaining[frame][pitch] = 0
                if pitch < Self.pitches - 1 { remaining[frame][pitch + 1] = 0 }
                if pitch > 0 { remaining[frame][pitch - 1] = 0 }
            }
        }

        for (start, pitch) in starts where start < count - 1 {
            // So lange weiter, bis der Ton `energyTolerance` Frames lang zu leise war
            var frame = start + 1, quiet = 0
            while frame < count - 1 && quiet < energyTolerance {
                quiet = remaining[frame][pitch] < frameThreshold ? quiet + 1 : 0
                frame += 1
            }
            frame -= quiet
            guard frame - start > minimumNoteFrames else { continue }
            clear(start..<frame, around: pitch)
            events.append((start, frame, pitch))
        }

        // „Melodia-Trick“: übrig gebliebene, lang klingende Töne ohne deutlichen Anschlag einsammeln,
        // vom lautesten an. Werte werden nur auf 0 gesetzt, daher reicht eine einmal sortierte Liste.
        var loud: [(value: Float, frame: Int, pitch: Int)] = []
        for frame in 0..<count {
            for pitch in 0..<Self.pitches where remaining[frame][pitch] > frameThreshold {
                loud.append((remaining[frame][pitch], frame, pitch))
            }
        }
        loud.sort { $0.value > $1.value }
        for candidate in loud where remaining[candidate.frame][candidate.pitch] > frameThreshold {
            let pitch = candidate.pitch, middle = candidate.frame
            remaining[middle][pitch] = 0

            var frame = middle + 1, quiet = 0
            while frame < count - 1 && quiet < energyTolerance {
                quiet = remaining[frame][pitch] < frameThreshold ? quiet + 1 : 0
                clear(frame..<(frame + 1), around: pitch)
                frame += 1
            }
            let end = frame - 1 - quiet

            frame = middle - 1; quiet = 0
            while frame > 0 && quiet < energyTolerance {
                quiet = remaining[frame][pitch] < frameThreshold ? quiet + 1 : 0
                clear(frame..<(frame + 1), around: pitch)
                frame -= 1
            }
            let start = frame + 1 + quiet
            guard end - start > minimumNoteFrames else { continue }
            events.append((start, end, pitch))
        }

        return events.map { event in
            let amplitude = (event.start..<event.end).map { frames[$0][event.pitch] }.reduce(0, +) / Float(event.end - event.start)
            return Note(start: time(ofFrame: event.start), end: time(ofFrame: event.end),
                        pitch: event.pitch + lowestPitch, amplitude: amplitude)
        }
        .sorted { ($0.start, $0.pitch) < ($1.start, $1.pitch) }
    }

    /// Zusätzliche Anschläge dort, wo ein Ton plötzlich lauter wird (wie get_infered_onsets)
    private static func inferredOnsets(onsets: [[Float]], frames: [[Float]]) -> [[Float]] {
        let count = frames.count
        var difference = Array(repeating: [Float](repeating: 0, count: pitches), count: count)
        var largest: Float = 0
        for frame in 2..<count {
            for pitch in 0..<pitches {
                let one = frames[frame][pitch] - frames[frame - 1][pitch]
                let two = frames[frame][pitch] - frames[frame - 2][pitch]
                let value = max(0, min(one, two))
                difference[frame][pitch] = value
                largest = max(largest, value)
            }
        }
        let largestOnset = onsets.map { $0.max() ?? 0 }.max() ?? 0
        guard largest > 0 else { return onsets }
        let scale = largestOnset / largest
        return (0..<count).map { frame in
            (0..<pitches).map { max(onsets[frame][$0], difference[frame][$0] * scale) }
        }
    }

    // MARK: Ton aus dem Video lesen

    /// Die Tonspur einer Datei als Mono-Samples mit 22 050 Hz
    static func loadAudio(from url: URL) async throws -> (samples: [Float], duration: Double) {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw VideoError.message("Das Video hat keine Tonspur")
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
        ])
        reader.add(output)
        guard reader.startReading() else {
            throw VideoError.message("Der Ton lässt sich nicht lesen")
        }
        var samples: [Float] = []
        while let buffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            var chunk = [Float](repeating: 0, count: length / MemoryLayout<Float>.size)
            chunk.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
            samples += chunk
        }
        if reader.status == .failed { throw reader.error ?? VideoError.message("Der Ton lässt sich nicht lesen") }
        return (samples, Double(samples.count) / sampleRate)
    }
}

/// Fehler mit einer verständlichen Meldung für die Oberfläche
enum VideoError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): return text }
    }
}
