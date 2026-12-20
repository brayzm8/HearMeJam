import SwiftUI

/// Die Bereiche der App
enum AppSection: Int, CaseIterable, Identifiable {
    case jam, detective, band, video

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .jam: return "JAM"
        case .detective: return "DETECTIVE"
        case .band: return "BAND"
        case .video: return "VIDEO"
        }
    }

    /// ⌘1 … ⌘4
    var key: KeyEquivalent { KeyEquivalent(Character(String(rawValue + 1))) }
}

/// Fenster-Rahmen: Kopfzeile mit Navigation, darunter der aktive Bereich
struct ContentView: View {
    @StateObject private var jamRecorder = AudioRecorder(duration: 10, keepsOnlyLatest: true)
    @StateObject private var transcriber = LiveTranscriber()
    @ObservedObject private var microphone = Microphone.shared
    @StateObject private var finder = SongFinder()
    @StateObject private var videoStudio = VideoStudio()
    @State private var section: AppSection = .jam

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Hairline()

            ZStack {
                switch section {
                case .jam:
                    JamView(recorder: jamRecorder, transcriber: transcriber, finder: finder)
                case .detective:
                    if #available(macOS 26.0, *) {
                        DetectiveView()
                    } else {
                        Text("DER DETEKTIV BRAUCHT MACOS 26 MIT APPLE INTELLIGENCE")
                            .font(Theme.label(11))
                            .foregroundStyle(Theme.muted)
                    }
                case .band:
                    BandView()
                case .video:
                    VideoView(studio: videoStudio)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 28 * ui)
        .frame(width: 760 * ui, height: 480 * ui)
        .background(Theme.background)
        .overlay(Grain().allowsHitTesting(false))
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    // MARK: Kopfzeile: Wortmarke, Navigation, Eingangspegel

    private var topBar: some View {
        ZStack {
            HStack(spacing: 0) {
                Text("HEARMEJAM")
                    .font(.system(size: 11 * ui, weight: .heavy).width(.expanded))
                    .tracking(1.5)
                    .foregroundStyle(.white)
                    .padding(.leading, 64) // Platz für die Fensterknöpfe
                Spacer()
                HStack(spacing: 8 * ui) {
                    Text("INPUT")
                        .font(Theme.label())
                        .foregroundStyle(Theme.muted)
                    LevelMeter(level: microphone.level) // Mikrofon läuft immer, Pegel also auch
                }
            }

            HStack(spacing: 28 * ui) {
                ForEach(AppSection.allCases) { item in
                    navItem(item)
                }
            }
        }
        .frame(height: 34)
    }

    private func navItem(_ item: AppSection) -> some View {
        let isActive = item == section
        return Button { select(item) } label: {
            HStack(spacing: 6 * ui) {
                Text(String(format: "%02d", item.rawValue + 1))
                    .foregroundStyle(isActive ? Theme.purple : Theme.faint)
                Text(item.title)
                    .foregroundStyle(isActive ? Color.white : Theme.muted)
            }
            .font(Theme.label())
            .frame(height: 34)
            .overlay(alignment: .bottom) {
                if isActive {
                    Theme.accent.frame(height: 2 * ui).offset(y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(item.key, modifiers: .command)
    }

    private func select(_ item: AppSection) {
        guard item != section else { return }
        jamRecorder.stopAll()
        transcriber.stop()
        section = item
    }
}
