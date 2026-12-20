import AVFoundation
import CoreGraphics
import Vision

/// Liest aus dem Bild ab, in welchem Bund die Greifhand gerade ist – aber nur dort, wo es eindeutig ist.
/// Derselbe Ton liegt auf der Gitarre oft an zwei, drei Stellen (z. B. B-Saite 4. Bund = G-Saite 8. Bund);
/// welche er spielt, verrät nur das Bild.
///
/// Je Bild:
/// 1. **Hände** mit Apples Vision (Gelenkpunkte). Die Greifhand ist die linke Hand des Spielers.
/// 2. **Hals ausrichten:** Ausschnitt so drehen, dass die Kanten längs des Halses (Griffbrett-Ränder,
///    Saiten) waagerecht liegen – dann sind sie am schärfsten.
/// 3. **Griffbrett:** das Band quer zum Hals, in dem die Bundstäbchen liegen (dort ist es in
///    Längsrichtung am unruhigsten); die Fingerspitzen liegen darin.
/// 4. **Bundstäbchen:** dünne Querlinien. Ihre Abstände schrumpfen zum Korpus hin von Bund zu Bund um
///    5,6 % (Faktor 2^(−1/12)); ein solches Raster wird in die gefundenen Linien gelegt.
/// 5. **Bundnummer:** Punkt-Einlagen liegen bei 3, 5, 7, 9, 12 (doppelt), 15, 17, 19, 21. Nur eine
///    Nummerierung des Rasters passt zum gefundenen Punktmuster.
/// 6. **Lage:** Bund, über dem der Zeigefinger (die tiefste Fingerspitze) liegt.
///
/// Passt etwas nicht eindeutig (zu wenige Linien, Punktmuster mehrdeutig, Hand verdeckt), gibt es
/// für dieses Bild nichts – dann entscheidet allein der Ton.
enum FretboardVision {
    /// Aus dem Bild: Zeigefinger über Bund `fret` (zur Zeit `time` im Video)
    struct HandPosition: Equatable {
        var time: Double
        var fret: Int
        var confidence: Double
    }

    /// Alles, was in einem Bild gefunden wurde (auch zum Nachprüfen)
    struct Reading {
        var angle = 0.0
        var origin = CGPoint.zero                // Mitte der Fingerspitzen; u, v werden von hier gemessen
        var band: ClosedRange<Double> = 0...0    // Griffbrett quer zum Hals (v)
        var wires: [Double] = []                 // gefundene Bundstäbchen (u, Richtung Kopfplatte positiv)
        var frets: [(number: Int, u: Double)] = []  // angepasstes Raster mit Nummern
        var tips: [(u: Double, fret: Int)] = []
        var fret: Int?
        var confidence = 0.0
        var problem: String?
    }

    /// Einlagen: Bünde mit einem Punkt (12 und 24 haben zwei)
    static let inlays: Set<Int> = [3, 5, 7, 9, 12, 15, 17, 19, 21]

    // MARK: Ganzes Video

    /// Lagen aus dem Video, etwa viermal pro Sekunde, nur die eindeutigen
    static func handPositions(in video: URL, every interval: Double = 0.25,
                              progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> [HandPosition] {
        let asset = AVURLAsset(url: video)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { return [] }
        let duration = try await asset.load(.duration).seconds
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { return [] }

        var result: [HandPosition] = []
        var next = 0.0
        while let buffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
            guard time >= next, let pixels = CMSampleBufferGetImageBuffer(buffer) else { continue }
            next = time + interval
            if let reading = read(pixels), let fret = reading.fret {
                result.append(HandPosition(time: time, fret: fret, confidence: reading.confidence))
            }
            if duration > 0 { progress(min(1, time / duration)) }
        }
        return smoothed(result)
    }

    /// Einzelne Ausreißer weg: Eine Lage zählt nur, wenn die Bilder kurz davor und danach ähnlich sind
    private static func smoothed(_ positions: [HandPosition]) -> [HandPosition] {
        positions.filter { position in
            let around = positions.filter { abs($0.time - position.time) <= 0.6 && $0.time != position.time }
            return around.contains { abs($0.fret - position.fret) <= 2 }
        }
    }

    // MARK: Ein Bild

    static func read(_ pixels: CVPixelBuffer) -> Reading? {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        try? VNImageRequestHandler(cvPixelBuffer: pixels).perform([request])
        guard let image = Gray(pixels) else { return nil }
        return read(image, hands: request.results ?? [])
    }

    static func read(_ image: Gray, hands: [VNHumanHandPoseObservation]) -> Reading? {
        guard let fretting = hands.first(where: { $0.chirality == .left }),
              let picking = hands.first(where: { $0.chirality == .right }) else { return nil }
        let w = Double(image.width), h = Double(image.height)
        func point(_ p: VNRecognizedPoint) -> CGPoint { CGPoint(x: p.location.x * w, y: p.location.y * h) }
        let tipNames: [VNHumanHandPoseObservation.JointName] = [.indexTip, .middleTip, .ringTip, .littleTip]
        let tips = tipNames.compactMap { name in (try? fretting.recognizedPoint(name)).flatMap { $0.confidence > 0.3 ? point($0) : nil } }
        let frettingPoints = ((try? fretting.recognizedPoints(.all)) ?? [:]).values.filter { $0.confidence > 0.3 }.map(point)
        let pickingPoints = ((try? picking.recognizedPoints(.all)) ?? [:]).values.filter { $0.confidence > 0.3 }.map(point)
        guard tips.count >= 3, pickingPoints.count >= 5 else { return nil }

        var reading = Reading()
        let origin = CGPoint(x: tips.map(\.x).reduce(0, +) / Double(tips.count), y: tips.map(\.y).reduce(0, +) / Double(tips.count))
        let pickingCenter = CGPoint(x: pickingPoints.map(\.x).reduce(0, +) / Double(pickingPoints.count),
                                    y: pickingPoints.map(\.y).reduce(0, +) / Double(pickingPoints.count))
        let distance = hypot(origin.x - pickingCenter.x, origin.y - pickingCenter.y)
        guard distance > 40 else { return nil }
        reading.origin = origin

        // 2. Hals ausrichten
        let rough = atan2(origin.y - pickingCenter.y, origin.x - pickingCenter.x)
        let angle = neckAngle(image, origin: origin, around: rough, size: distance)
        reading.angle = angle
        let strip = Strip(image: image, origin: origin, angle: angle,
                          u: -0.8 * distance...(1.3 * distance), v: -0.3 * distance...(0.3 * distance))

        // Wo die Hand den Hals verdeckt (u), und wo die Fingerspitzen liegen
        let handU = frettingPoints.map { strip.coordinates(of: $0).u }
        let covered = (handU.min()! - 0.03 * distance)...(handU.max()! + 0.03 * distance)
        let tipCoordinates = tips.map { strip.coordinates(of: $0) }

        // 3. Griffbrett
        guard let band = strip.fretboard(around: tipCoordinates.map(\.v), covered: covered, size: distance) else {
            reading.problem = "kein Griffbrett"; return reading
        }
        reading.band = band

        // 4. Bundstäbchen und Raster
        let wires = strip.wires(in: band, covered: covered)
        reading.wires = wires
        guard wires.count >= 5, let grid = fitGrid(wires, minimumGap: 0.02 * distance) else {
            reading.problem = "zu wenige Bundstäbchen (\(wires.count))"; return reading
        }

        // 5. Nummerierung über die Punkte
        guard let numbering = number(grid: grid, strip: strip, band: band, covered: covered) else {
            // zum Nachprüfen: Raster ohne echte Nummern (relativ, ab 100)
            reading.frets = (-12...12).map { (100 + $0, grid.position($0)) }
            reading.problem = "Punktmuster nicht eindeutig"; return reading
        }
        reading.frets = (0...22).map { ($0, grid.position($0 - numbering.offset)) }
        reading.confidence = numbering.confidence * min(1, Double(grid.inliers) / 8)

        // 6. Fingerspitzen → Bund (zwischen Stäbchen n−1 und n), nur die auf dem Griffbrett
        reading.tips = tipCoordinates.filter { band.contains($0.v) || abs($0.v - band.clamped($0.v)) < 0.03 * distance }.compactMap { tip in
            guard let fret = (1...22).first(where: { n in
                let low = grid.position(n - numbering.offset), high = grid.position(n - 1 - numbering.offset)
                return tip.u >= min(low, high) && tip.u < max(low, high)
            }) else { return nil }
            return (tip.u, fret)
        }
        guard let lowest = reading.tips.map(\.fret).min() else { reading.problem = "Finger nicht auf dem Griffbrett"; return reading }
        reading.fret = lowest
        return reading
    }

    // MARK: Hals ausrichten

    /// Winkel des Halses: Längs des Halses laufen viele Kanten (Griffbrett-Ränder, Saiten). Liegen sie
    /// waagerecht, ist das Zeilenprofil der Querkanten am spitzesten.
    private static func neckAngle(_ image: Gray, origin: CGPoint, around rough: Double, size: Double) -> Double {
        func score(_ angle: Double) -> Double {
            let strip = Strip(image: image, origin: origin, angle: angle,
                              u: -0.8 * size...(1.3 * size), v: -0.35 * size...(0.35 * size), step: 2)
            let rows = strip.rowEdges(covered: nil)
            let total = rows.reduce(0, +), squares = rows.map { $0 * $0 }.reduce(0, +)
            return total > 0 ? squares / (total * total) * Double(rows.count) : 0
        }
        var best = (score: -1.0, angle: rough)
        for step in stride(from: -26, through: 26, by: 2) {
            let angle = rough + Double(step) * .pi / 180
            let value = score(angle)
            if value > best.score { best = (value, angle) }
        }
        let coarse = best.angle
        for step in [-1, 1] {
            let angle = coarse + Double(step) * .pi / 180
            let value = score(angle)
            if value > best.score { best = (value, angle) }
        }
        return best.angle
    }

    // MARK: Raster der Bundstäbchen

    /// Bundraster: Stäbchen t (relativ, t = 0 ist ein gefundenes) liegt bei `bridge + scale · 2^(−t/12)`.
    /// Wachsende t gehen zum Korpus (kleinere u).
    struct Grid {
        var bridge: Double
        var scale: Double
        var inliers: Int
        func position(_ t: Int) -> Double { bridge + scale * pow(2, -Double(t) / 12) }
    }

    /// Raster in die gefundenen Linien legen (RANSAC): Zwei Linien als Bund t und t+m annehmen, daraus
    /// das Raster berechnen und zählen, wie viele andere Linien darauf liegen
    private static func fitGrid(_ wires: [Double], minimumGap: Double) -> Grid? {
        let sorted = wires.sorted(by: >)   // von der Kopfplatte zum Korpus
        var best: Grid?
        for i in sorted.indices {
            for j in sorted.indices where j > i && j <= i + 4 {
                for m in 1...4 {
                    // Linie i = Bund 0 (relativ), Linie j = Bund m
                    let factor = pow(2, -Double(m) / 12)
                    let scale = (sorted[i] - sorted[j]) / (1 - factor)
                    guard scale > 0 else { continue }
                    let grid = Grid(bridge: sorted[i] - scale, scale: scale, inliers: 0)
                    // Abstand von Bund 0 zu Bund 1 muss eine sinnvolle Größe haben
                    guard grid.position(0) - grid.position(1) > minimumGap else { continue }
                    let count = inlierCount(grid, sorted)
                    if count > (best?.inliers ?? 2) { best = Grid(bridge: grid.bridge, scale: scale, inliers: count) }
                }
            }
        }
        guard let best, best.inliers >= 5 else { return nil }
        return refine(best, sorted)
    }

    /// Wie viele Linien höchstens 15 % eines Bundabstands neben einem Rasterbund liegen
    private static func inlierCount(_ grid: Grid, _ wires: [Double]) -> Int {
        var used = Set<Int>()
        for wire in wires {
            guard let t = nearest(grid, wire) else { continue }
            let gap = grid.position(t - 1) - grid.position(t)
            if abs(grid.position(t) - wire) < 0.15 * gap { used.insert(t) }
        }
        return used.count
    }

    private static func nearest(_ grid: Grid, _ u: Double) -> Int? {
        let ratio = (u - grid.bridge) / grid.scale
        guard ratio > 0 else { return nil }
        return Int((-12 * log2(ratio)).rounded())
    }

    /// Feinschliff: kleinste Quadrate über die Linien, die auf dem Raster liegen
    private static func refine(_ grid: Grid, _ wires: [Double]) -> Grid {
        var pairs: [(x: Double, u: Double)] = []
        for wire in wires {
            guard let t = nearest(grid, wire) else { continue }
            let gap = grid.position(t - 1) - grid.position(t)
            if abs(grid.position(t) - wire) < 0.15 * gap { pairs.append((pow(2, -Double(t) / 12), wire)) }
        }
        let meanX = pairs.map(\.x).reduce(0, +) / Double(pairs.count), meanU = pairs.map(\.u).reduce(0, +) / Double(pairs.count)
        let variance = pairs.map { pow($0.x - meanX, 2) }.reduce(0, +)
        guard variance > 0 else { return grid }
        let scale = pairs.map { ($0.x - meanX) * ($0.u - meanU) }.reduce(0, +) / variance
        guard scale > 0 else { return grid }
        return Grid(bridge: meanU - scale * meanX, scale: scale, inliers: grid.inliers)
    }

    // MARK: Nummerierung über die Punkt-Einlagen

    /// Welche Nummer hat Rasterbund 0? Für jede mögliche Nummerierung wird geprüft, ob genau in den
    /// Feldern mit Einlage ein Punkt zu sehen ist (bei 12 zwei, oben und unten) und in den anderen nicht.
    private static func number(grid: Grid, strip: Strip, band: ClosedRange<Double>, covered: ClosedRange<Double>)
        -> (offset: Int, confidence: Double)? {
        let height = band.upperBound - band.lowerBound
        let middle = (band.lowerBound + band.upperBound) / 2
        // Punktstärke je Feld (zwischen Stäbchen t−1 und t): Kontrast der Feldmitte zum Rest des Felds
        var fields: [(t: Int, center: Double, upper: Double, lower: Double)] = []
        for t in -24...24 {
            let high = grid.position(t - 1), low = grid.position(t)
            let width = high - low
            guard width > 3, low > strip.u.lowerBound + 2, high < strip.u.upperBound - 2,
                  !covered.overlaps(low...high) else { continue }
            let center = (low + high) / 2
            let spot = 0.18 * min(width, height)
            func contrast(_ v: Double) -> Double {
                let inside = strip.mean(u: (center - spot)...(center + spot), v: (v - spot)...(v + spot))
                let around = strip.mean(u: (low + 0.15 * width)...(high - 0.15 * width), v: band)
                return abs(inside - around)
            }
            fields.append((t, contrast(middle), contrast(middle + 0.25 * height), contrast(middle - 0.25 * height)))
        }
        guard fields.count >= 4 else { return nil }
        let all = fields.flatMap { [$0.center, $0.upper, $0.lower] }
        let mean = all.reduce(0, +) / Double(all.count)
        let spread = sqrt(all.map { pow($0 - mean, 2) }.reduce(0, +) / Double(all.count)) + 1e-6

        var scores: [(offset: Int, score: Double)] = []
        for offset in -10...30 {
            var score = 0.0, counted = 0
            for field in fields {
                let fret = field.t + offset
                guard (1...22).contains(fret) else { continue }
                counted += 1
                let single = (field.center - mean) / spread
                let double = ((field.upper + field.lower) / 2 - mean) / spread
                if fret == 12 { score += double - single }
                else if inlays.contains(fret) { score += single - 0.5 * max(0, double) }
                else { score -= max(0, single) + max(0, double) }
            }
            // Felder außerhalb des Griffbretts (vor Bund 1 oder hinter Bund 22) passen nicht
            let outside = fields.filter { !(1...22).contains($0.t + offset) }.count
            if counted >= 4 { scores.append((offset, score - 0.5 * Double(outside))) }
        }
        let ranked = scores.sorted { $0.score > $1.score }
        guard let best = ranked.first, best.score > 1.5 else { return nil }
        let margin = best.score - (ranked.dropFirst().first?.score ?? 0)
        guard margin > 1 else { return nil }
        return (best.offset, min(1, margin / 4))
    }
}

// MARK: Bild und gedrehter Ausschnitt

/// Graustufenbild (0…1), y nach oben wie bei Vision
struct Gray {
    let width: Int
    let height: Int
    var pixels: [Float]

    init?(_ buffer: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        width = CVPixelBufferGetWidth(buffer)
        height = CVPixelBufferGetHeight(buffer)
        let row = CVPixelBufferGetBytesPerRow(buffer)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        var pixels = [Float](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let p = bytes + y * row + x * 4   // BGRA
                pixels[y * width + x] = (0.11 * Float(p[0]) + 0.59 * Float(p[1]) + 0.3 * Float(p[2])) / 255
            }
        }
        self.pixels = pixels
    }

    init(_ image: CGImage) {
        width = image.width
        height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height)
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        pixels = bytes.map { Float($0) / 255 }
    }

    /// Wert an (x, y), bilinear; NaN außerhalb
    func at(_ x: Double, _ y: Double) -> Float {
        let row = Double(height - 1) - y
        guard x >= 0, row >= 0, x < Double(width - 1), row < Double(height - 1) else { return .nan }
        let x0 = Int(x), y0 = Int(row)
        let fx = Float(x - Double(x0)), fy = Float(row - Double(y0))
        let a = pixels[y0 * width + x0], b = pixels[y0 * width + x0 + 1]
        let c = pixels[(y0 + 1) * width + x0], d = pixels[(y0 + 1) * width + x0 + 1]
        return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
    }
}

/// Ausschnitt längs des Halses: u entlang (Richtung Kopfplatte positiv), v quer
struct Strip {
    let image: Gray
    let origin: CGPoint
    let angle: Double
    let u: ClosedRange<Double>
    let v: ClosedRange<Double>
    var step = 1.0

    var columns: [Double] { Array(stride(from: u.lowerBound, through: u.upperBound, by: step)) }
    var rows: [Double] { Array(stride(from: v.lowerBound, through: v.upperBound, by: 1)) }

    func value(_ u: Double, _ v: Double) -> Float {
        image.at(origin.x + u * cos(angle) - v * sin(angle), origin.y + u * sin(angle) + v * cos(angle))
    }

    func coordinates(of point: CGPoint) -> (u: Double, v: Double) {
        let dx = point.x - origin.x, dy = point.y - origin.y
        return (dx * cos(angle) + dy * sin(angle), -dx * sin(angle) + dy * cos(angle))
    }

    /// Querkanten je Zeile (Hell-Dunkel-Wechsel quer zum Hals), ohne die verdeckten Spalten
    func rowEdges(covered: ClosedRange<Double>?) -> [Double] {
        rows.map { v in
            var sum = 0.0, count = 0
            for u in columns where !(covered?.contains(u) ?? false) {
                let a = value(u, v + 1), b = value(u, v - 1)
                if a.isFinite && b.isFinite { sum += Double(abs(a - b)); count += 1 }
            }
            return count > 0 ? sum / Double(count) : 0
        }
    }

    /// Griffbrett: das Band um die Fingerspitzen, in dem es in Längsrichtung am unruhigsten ist
    /// (Bundstäbchen, Punkte) – begrenzt von den stärksten Querkanten
    func fretboard(around tips: [Double], covered: ClosedRange<Double>, size: Double) -> ClosedRange<Double>? {
        let rows = self.rows
        let along = rows.map { v -> Double in
            var sum = 0.0, count = 0
            for u in stride(from: u.lowerBound, through: u.upperBound, by: 2) where !covered.contains(u) {
                let a = value(u + 1, v), b = value(u - 1, v)
                if a.isFinite && b.isFinite { sum += Double(abs(a - b)); count += 1 }
            }
            return count > 0 ? sum / Double(count) : 0
        }
        let across = rowEdges(covered: covered)
        let tip = tips.sorted()[tips.count / 2]
        guard let center = rows.indices.min(by: { abs(rows[$0] - tip) < abs(rows[$1] - tip) }) else { return nil }
        // Kanten: oberhalb und unterhalb der Fingerspitzen die stärkste Querkante, dazwischen soll es unruhig sein
        var best: (score: Double, low: Int, high: Int)?
        let reach = Int(0.25 * size)
        for low in max(1, center - reach)..<center {
            for high in (center + 1)..<min(rows.count - 1, center + reach) {
                let height = Double(high - low)
                guard height > 0.05 * size, height < 0.28 * size else { continue }
                let inside = along[low...high].reduce(0, +) / Double(high - low + 1)
                let score = across[low] + across[high] + inside
                if score > best?.score ?? -1 { best = (score, low, high) }
            }
        }
        guard let best else { return nil }
        return rows[best.low]...rows[best.high]
    }

    /// Bundstäbchen: dünne Querlinien im oberen und unteren Drittel des Griffbretts (die Mitte hat Punkte)
    func wires(in band: ClosedRange<Double>, covered: ClosedRange<Double>) -> [Double] {
        let height = band.upperBound - band.lowerBound
        let outerRows = stride(from: band.lowerBound + 0.08 * height, through: band.lowerBound + 0.33 * height, by: 1).map { $0 }
            + stride(from: band.upperBound - 0.33 * height, through: band.upperBound - 0.08 * height, by: 1).map { $0 }
        let us = Array(stride(from: u.lowerBound + 3, through: u.upperBound - 3, by: 0.5))
        let ridge = us.map { u -> Double in
            var sum = 0.0, count = 0
            for v in outerRows {
                let center = value(u, v), left = value(u - 1.5, v), right = value(u + 1.5, v)
                if center.isFinite && left.isFinite && right.isFinite {
                    sum += Double(abs(2 * center - left - right)); count += 1
                }
            }
            return count > 0 ? sum / Double(count) : 0
        }
        var found: [Double] = []
        for index in 6..<(us.count - 6) where !covered.contains(us[index]) {
            let near = ridge[(index - 6)...(index + 6)]
            let wide = ridge[max(0, index - 30)...min(ridge.count - 1, index + 30)]
            let mean = wide.reduce(0, +) / Double(wide.count)
            if ridge[index] == near.max(), ridge[index] > 1.4 * mean { found.append(us[index]) }
        }
        return found
    }

    /// Mittlere Helligkeit in einem Rechteck des Ausschnitts
    func mean(u: ClosedRange<Double>, v: ClosedRange<Double>) -> Double {
        var sum = 0.0, count = 0
        for x in stride(from: u.lowerBound, through: u.upperBound, by: 1) {
            for y in stride(from: v.lowerBound, through: v.upperBound, by: 1) {
                let value = value(x, y)
                if value.isFinite { sum += Double(value); count += 1 }
            }
        }
        return count > 0 ? sum / Double(count) : 0
    }
}

private extension ClosedRange where Bound == Double {
    func clamped(_ value: Double) -> Double { Swift.min(upperBound, Swift.max(lowerBound, value)) }
}
