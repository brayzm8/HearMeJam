import SwiftUI

/// Songtext eines erkannten Songs. Mit „Mitsingen“ hört die App zu und markiert die aktuelle Zeile.
struct LyricsView: View {
    let match: SongFinder.Match
    let onClose: () -> Void

    @StateObject private var loader = LyricsLoader()
    @StateObject private var transcriber = LiveTranscriber()
    @State private var isFollowing = false
    @State private var currentLine: Int?
    @State private var follower: LyricsFollower? // verfolgt Zeile für Zeile, siehe LyricsFollower
    /// Fallback, falls die Sprache des Songtexts nicht erkannt wird: Einstellung aus dem JAM-Bereich
    @AppStorage("transcriptLanguage") private var language = "en-US"
    /// Aus dem Songtext erkannte Sprache (z. B. „de-DE“) und die fürs Mitsingen gewählte
    @State private var detectedLocale: String?
    @State private var followLocale: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                sidebar
                    .frame(width: 250 * ui, alignment: .topLeading)
                Theme.hairline.frame(width: 1)
                lyricsColumn
                    .padding(.leading, 28 * ui)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            Hairline()
            bottomBar
        }
        .task(id: match.id) {
            await loader.load(title: match.title, artist: match.artist)
        }
        .onChange(of: transcriber.text) { _ in followSinging() }
        .onChange(of: loader.lyrics) { lyrics in
            // Sprache des Songtexts erkennen und Mitsingen automatisch darauf stellen
            detectedLocale = lyrics.flatMap { LyricsFollower.speechLocale(for: $0.lines) }
            followLocale = detectedLocale
        }
        .onDisappear { transcriber.stop() }
    }

    // MARK: Links: Song-Infos

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: close) {
                Text("← ZURÜCK")
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .font(Theme.label())
            .foregroundStyle(Theme.muted)
            .padding(.vertical, 16 * ui)

            Hairline()

            Text("SONGTEXT")
                .font(Theme.label())
                .foregroundStyle(Theme.muted)
                .padding(.top, 22 * ui)
            Text(match.title.uppercased())
                .font(Theme.display(56))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.4)
                .padding(.top, 8 * ui)
            Text(match.artist.uppercased())
                .font(Theme.label(11))
                .foregroundStyle(.white)
                .padding(.top, 8 * ui)
            if let details {
                Text(details)
                    .font(Theme.label())
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 6 * ui)
            }

            Spacer()

            if loader.state == .loaded {
                followControls
            }
        }
        .padding(.trailing, 20 * ui)
    }

    /// Mitsingen starten/stoppen, darunter was gerade erkannt wird
    private var followControls: some View {
        VStack(alignment: .leading, spacing: 10 * ui) {
            if isFollowing {
                if let followError {
                    Text(followError)
                        .font(.system(size: 13 * ui, design: .serif).italic())
                        .foregroundStyle(Theme.purple)
                } else {
                    HStack(spacing: 8 * ui) {
                        StatusDot(state: .recording)
                        Text("HÖRT MIT")
                    }
                    .foregroundStyle(.white)
                    Text(transcriber.text.isEmpty ? "Sing einfach los …" : "“\(transcriber.text)”")
                        .font(.system(size: 14 * ui, design: .serif).italic())
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                        .truncationMode(.head) // die neuesten Wörter zeigen
                }
            }

            HStack(spacing: 14 * ui) {
                Button(action: toggleFollowing) {
                    Text(isFollowing ? "■ MITSINGEN BEENDEN" : "● MITSINGEN")
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])
                .foregroundStyle(isFollowing ? Color.white : Theme.purple)
                .help("Die App hört zu und markiert die Zeile, die du gerade singst (Leertaste)")

                if !isFollowing {
                    ForEach(localeOptions, id: \.self) { identifier in
                        TextAction(title: LyricsFollower.shortName(of: identifier)) { followLocale = identifier }
                            .foregroundStyle(identifier == selectedLocale ? Color.white : Theme.faint)
                    }
                    if detectedLocale != nil, selectedLocale == detectedLocale {
                        Text("AUTO")
                            .foregroundStyle(Theme.muted)
                            .help("Sprache aus dem Songtext erkannt")
                    }
                }
            }
        }
        .font(Theme.label())
        .padding(.bottom, 16 * ui)
    }

    // MARK: Rechts: Text

    @ViewBuilder
    private var lyricsColumn: some View {
        switch loader.state {
        case .loading:
            message("LÄDT SONGTEXT …")
        case .notFound:
            message("KEIN SONGTEXT GEFUNDEN", detail: "Weder LRCLIB noch lyrics.ovh kennen diesen Song.")
        case .failed(let error):
            message("FEHLER", detail: error)
        case .loaded:
            if let lyrics = loader.lyrics {
                lyricsList(lyrics)
            }
        }
    }

    private func lyricsList(_ lyrics: LyricsLoader.Lyrics) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 6 * ui) {
                    ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                        if line.trimmingCharacters(in: .whitespaces).isEmpty {
                            Color.clear.frame(height: 14 * ui) // Abstand zwischen Strophen
                        } else {
                            Text(line)
                                .font(.system(size: 19 * ui, design: .serif))
                                .foregroundStyle(style(forLine: index))
                                .scaleEffect(index == currentLine ? 1.05 : 1, anchor: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture { jump(to: index) } // beim Mitsingen: hier weitermachen
                                .id(index)
                        }
                    }
                }
                .padding(.vertical, 24 * ui)
                .padding(.trailing, 8 * ui)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: currentLine) { line in
                guard let line else { return }
                withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo(line, anchor: .center) }
            }
        }
    }

    /// Aktuelle Zeile im Verlauf, schon gesungene gedimmt, kommende normal
    private func style(forLine index: Int) -> AnyShapeStyle {
        guard isFollowing, let currentLine else { return AnyShapeStyle(Color.white.opacity(0.85)) }
        if index == currentLine { return AnyShapeStyle(Theme.accent) }
        return AnyShapeStyle(Color.white.opacity(index < currentLine ? 0.35 : 0.85))
    }

    private func message(_ title: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 10 * ui) {
            Text(title)
                .font(Theme.label(11))
                .foregroundStyle(.white)
            if let detail {
                Text(detail)
                    .font(.system(size: 17 * ui, design: .serif).italic())
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.top, 70 * ui)
    }

    // MARK: Unten

    private var bottomBar: some View {
        HStack(spacing: 24 * ui) {
            Text("QUELLE: \(loader.lyrics?.source ?? "LRCLIB.NET · LYRICS.OVH")").foregroundStyle(Theme.muted)
            Spacer()
        }
        .font(Theme.label())
        .foregroundStyle(.white)
        .frame(height: 44 * ui)
    }

    // MARK: Mitsingen

    private func toggleFollowing() {
        if isFollowing {
            transcriber.stop()
            isFollowing = false
            currentLine = nil
            follower = nil
        } else {
            // Start bei der ersten Zeile, dann Zeile für Zeile
            follower = loader.lyrics.flatMap { LyricsFollower(lines: $0.lines) }
            currentLine = follower?.line
            isFollowing = true
            transcriber.start(locale: Locale(identifier: selectedLocale))
        }
    }

    private func close() {
        transcriber.stop()
        onClose()
    }

    /// Bei jedem neu erkannten Wort prüfen, ob schon die nächste Zeile dran ist
    private func followSinging() {
        guard isFollowing, var tracker = follower else { return }
        tracker.update(spoken: LyricsFollower.words(transcriber.text))
        follower = tracker
        if tracker.line != currentLine {
            withAnimation(.easeOut(duration: 0.3)) { currentLine = tracker.line }
        }
    }

    /// Klick auf eine Zeile beim Mitsingen: ab dieser Zeile weiterverfolgen
    private func jump(to index: Int) {
        guard isFollowing, var tracker = follower else { return }
        tracker.jump(to: index, spokenCount: LyricsFollower.words(transcriber.text).count)
        follower = tracker
        withAnimation(.easeOut(duration: 0.3)) { currentLine = tracker.line }
    }

    /// Sprache fürs Mitsingen: von Hand gewählt, sonst erkannt, sonst wie im JAM-Bereich
    private var selectedLocale: String {
        followLocale ?? detectedLocale ?? language
    }

    /// EN und DE immer, dazu die erkannte Sprache, falls es eine andere ist (z. B. FR)
    private var localeOptions: [String] {
        var options = ["en-US", "de-DE"]
        if let detectedLocale, !options.contains(detectedLocale) { options.append(detectedLocale) }
        return options
    }

    private var followError: String? {
        switch transcriber.status {
        case .unavailable(let message): return message
        default: return nil
        }
    }

    // MARK: Abgeleitete Werte

    /// „ALBUM · 5:51“
    private var details: String? {
        guard let lyrics = loader.lyrics else { return nil }
        var parts: [String] = []
        if let album = lyrics.album, !album.isEmpty { parts.append(album.uppercased()) }
        if let duration = lyrics.duration {
            parts.append(String(format: "%d:%02d", Int(duration) / 60, Int(duration) % 60))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

}
