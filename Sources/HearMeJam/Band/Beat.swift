import Foundation

/// Der Takt: wann die Schläge kommen. Zeiten in Sekunden auf der Uhr des Macs
/// (wie `AVAudioTime.seconds(forHostTime:)`).
struct Beat: Equatable {
    static let beatsPerBar = 4

    /// Zeitpunkt eines Schlags
    var time: Double
    /// Nummer dieses Schlags; 0, 4, 8 … sind die „1“ eines Takts
    var number: Int
    /// Sekunden pro Schlag
    var period: Double

    var bpm: Double { 60 / period }

    /// Zeitpunkt des Schlags mit Nummer `position` (auch Zwischenwerte, 12.5 = Achtel nach Schlag 12)
    func time(ofBeat position: Double) -> Double {
        time + (position - Double(number)) * period
    }

    /// Wo im Takt ist der Zeitpunkt `time`? 12.5 = eine Achtel nach Schlag 12
    func position(at time: Double) -> Double {
        Double(number) + (time - self.time) / period
    }

    /// Nummer der nächsten „1“ nach der Position
    static func nextBar(after position: Double) -> Int {
        (Int(position.rounded(.down)) / beatsPerBar + 1) * beatsPerBar
    }
}
