import SwiftUI

/// Bereich 02: Ein Team von Agenten ermittelt vollautomatisch, welcher Song gesungen wird.
/// Links das Ergebnis, darunter das Gehörte, rechts das Ermittlungsprotokoll.
/// Oben rechts werden die Agenten ein- und ausgeschaltet (AgentsButton).
@available(macOS 26.0, *)
struct DetectiveView: View {
    @StateObject private var textAgent = TextAgent()
    @ObservedObject private var team = AgentTeam.shared
    /// Dieselbe Spracheinstellung wie im JAM-Bereich
    @AppStorage("transcriptLanguage") private var language = "en-US"

    private var isActive: Bool {
        textAgent.phase == .listening || textAgent.phase == .investigating
    }

    /// Ohne eingeschalteten Agenten gibt es niemanden, der ermittelt
    private var canStart: Bool {
        team.isActive(.text)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Oben rechts: Agenten ein- und ausschalten
            HStack {
                Spacer()
                AgentsButton()
            }
            .padding(.top, 14 * ui)

            Spacer(minLength: 0)
            HStack(alignment: .center) {
                hero
                Spacer()
                VStack(spacing: 14 * ui) {
                    RecordButton(isRecording: isActive, progress: 0,
                                 shortcut: KeyboardShortcut(.space, modifiers: [])) {
                        isActive ? textAgent.stop() : textAgent.start(locale: Locale(identifier: language))
                    }
                    .disabled(!canStart && !isActive)
                    .opacity(canStart || isActive ? 1 : 0.3)
                    Text(isActive ? "STOP" : "START")
                        .font(Theme.label())
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 0)

            HStack(alignment: .top, spacing: 28 * ui) {
                HeardText(transcriber: textAgent.transcriber, isActive: isActive)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                protocolPanel
                    .frame(width: 340 * ui, alignment: .topLeading)
            }
            .frame(height: 170 * ui)
            .padding(.bottom, 16 * ui)

            Hairline()
            bottomBar
        }
        .onReceive(textAgent.transcriber.$text) { textAgent.transcriptChanged($0) }
        // Agent während der Ermittlung ausgeschaltet: sofort aufhören
        .onChange(of: canStart) { _, isOn in
            if !isOn { textAgent.stop() }
        }
        .onDisappear { textAgent.stop() }
    }

    // MARK: Große Anzeige

    private var hero: some View {
        VStack(alignment: .leading, spacing: 18 * ui) {
            Text(headline)
                .font(Theme.display(110))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.3)
                .frame(width: 520 * ui, height: 128 * ui, alignment: .bottomLeading)
                .id(headline)
                .transition(.opacity)
            HStack(spacing: 10 * ui) {
                StatusDot(state: textAgent.phase == .solved ? .playing : isActive ? .recording : .idle)
                Text(status)
                    .foregroundStyle(statusIsProblem ? Theme.purple : .white)
                    .lineLimit(1)
                if let score = shownScore {
                    Text("\(score) %").foregroundStyle(Theme.muted)
                }
            }
            .font(Theme.label(11))
            .padding(.leading, 6 * ui)
        }
        .animation(.easeOut(duration: 0.25), value: headline)
    }

    private var headline: String {
        switch textAgent.phase {
        case .idle: return canStart ? "WER SINGT DA?" : "KEIN AGENT AKTIV"
        case .listening: return "HÖRT ZU …"
        case .investigating: return "ERMITTELT …"
        case .solved: return textAgent.solution?.title.uppercased() ?? "GELÖST"
        case .unavailable: return "NICHT VERFÜGBAR"
        }
    }

    private var status: String {
        switch textAgent.phase {
        case .idle: return canStart ? "START DRÜCKEN UND SINGEN" : "OBEN RECHTS EINEN AGENTEN EINSCHALTEN"
        case .listening, .investigating:
            // Live der aktuelle Hauptverdacht
            if let top = textAgent.suspects.first {
                return "VERDACHT: \(top.title) – \(top.artist)".uppercased()
            }
            return textAgent.phase == .investigating ? "APPLE INTELLIGENCE ARBEITET" : "SING EINFACH WEITER"
        case .solved: return textAgent.solution?.artist.uppercased() ?? ""
        case .unavailable(let message): return message.uppercased()
        }
    }

    /// Übereinstimmung des Hauptverdachts bzw. der Lösung
    private var shownScore: Int? {
        if textAgent.phase == .solved { return textAgent.solution?.score }
        guard isActive else { return nil }
        return textAgent.suspects.first?.score
    }

    private var statusIsProblem: Bool {
        if case .unavailable = textAgent.phase { return true }
        return false
    }

    // MARK: Ermittlungsprotokoll

    private var protocolPanel: some View {
        VStack(alignment: .leading, spacing: 10 * ui) {
            Text("ERMITTLUNGSPROTOKOLL")
                .foregroundStyle(Theme.muted)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 6 * ui) {
                        if textAgent.log.isEmpty {
                            Text("Hier erscheint jeder Schritt, den der Agent selbst entscheidet.")
                                .font(.system(size: 13 * ui, design: .serif).italic())
                                .foregroundStyle(Theme.muted)
                        }
                        ForEach(textAgent.log) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: 8 * ui) {
                                Text(tag(for: entry.kind))
                                    .foregroundStyle(color(for: entry.kind))
                                    .frame(width: 52 * ui, alignment: .leading)
                                Text(entry.text)
                                    .foregroundStyle(Color.white.opacity(0.85))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .id(entry.id)
                        }
                        if textAgent.phase == .solved, let reasoning = textAgent.reasoning {
                            Text(reasoning)
                                .font(.system(size: 13 * ui, design: .serif).italic())
                                .foregroundStyle(Theme.muted)
                                .padding(.top, 4 * ui)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: textAgent.log.count) { _, _ in
                    guard let last = textAgent.log.last else { return }
                    withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
        .font(Theme.label(10))
    }

    private func tag(for kind: TextAgent.LogEntry.Kind) -> String {
        switch kind {
        case .listen: return "HÖRT"
        case .search: return "SUCHT"
        case .check: return "PRÜFT"
        case .verdict: return "URTEIL"
        case .problem: return "FEHLER"
        }
    }

    private func color(for kind: TextAgent.LogEntry.Kind) -> Color {
        switch kind {
        case .listen: return Theme.muted
        case .search: return Theme.blue
        case .check: return Theme.purple
        case .verdict: return .white
        case .problem: return Theme.purple
        }
    }

    // MARK: Unten

    private var bottomBar: some View {
        HStack(spacing: 24 * ui) {
            Text("APPLE INTELLIGENCE · LOKAL · GENIUS").foregroundStyle(Theme.muted)
            Spacer()
            HStack(spacing: 8 * ui) {
                ForEach([(label: "EN", code: "en-US"), (label: "DE", code: "de-DE")], id: \.code) { option in
                    TextAction(title: option.label) { language = option.code }
                        .foregroundStyle(language == option.code ? Color.white : Theme.faint)
                }
            }
            .disabled(isActive)
            HStack(spacing: 8 * ui) {
                Text(isActive ? "STOPPEN" : "STARTEN").foregroundStyle(Theme.muted)
                KeyCap(text: "LEERTASTE")
            }
        }
        .font(Theme.label())
        .foregroundStyle(.white)
        .frame(height: 44 * ui)
    }
}

/// Was der Detektiv gerade hört (eigene View, damit sie bei jedem neuen Wort aktualisiert wird)
@available(macOS 26.0, *)
private struct HeardText: View {
    @ObservedObject var transcriber: LiveTranscriber
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10 * ui) {
            Text("GEHÖRT")
                .font(Theme.label(10))
                .foregroundStyle(Theme.muted)
            Text(transcriber.text.isEmpty
                 ? (isActive ? "Sing einfach los …" : "Noch nichts gehört.")
                 : "“\(transcriber.text)”")
                .font(.system(size: 17 * ui, design: .serif).italic())
                .foregroundStyle(transcriber.text.isEmpty ? Theme.muted : .white)
                .lineLimit(5)
                .truncationMode(.head) // die neuesten Wörter zeigen
        }
    }
}
