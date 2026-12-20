import SwiftUI

/// Fenster zum Einrichten der Songsuche: Genius-Token eingeben und speichern
struct GeniusTokenSheet: View {
    @ObservedObject var finder: SongFinder
    /// Wird nach dem Speichern aufgerufen, z. B. um die Suche zu wiederholen
    let onSave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var token = ""

    private var trimmedToken: String { token.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18 * ui) {
            Text("SONGSUCHE EINRICHTEN")
                .font(Theme.label())
                .foregroundStyle(Theme.muted)
            Text("GENIUS-TOKEN")
                .font(Theme.display(48))
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 8 * ui) {
                Text("01  Kostenloses Konto bei genius.com anlegen")
                Text("02  Unter API Clients einen neuen Client erstellen")
                Text("03  „Generate Access Token“ klicken und hier einfügen")
            }
            .font(Theme.label(11))
            .foregroundStyle(Theme.muted)

            TextAction(title: "GENIUS.COM/API-CLIENTS ↗") {
                if let url = URL(string: "https://genius.com/api-clients") { NSWorkspace.shared.open(url) }
            }
            .font(Theme.label(11))
            .foregroundStyle(.white)

            SecureField(finder.hasToken ? "NEUEN TOKEN EINFÜGEN" : "ACCESS TOKEN EINFÜGEN", text: $token)
                .textFieldStyle(.plain)
                .font(Theme.label(13))
                .padding(10 * ui)
                .overlay(RoundedRectangle(cornerRadius: 4 * ui).stroke(Theme.faint, lineWidth: 1))
                .onSubmit(save)

            Hairline()

            HStack(spacing: 24 * ui) {
                TextAction(title: "SPEICHERN ↵", action: save)
                    .disabled(trimmedToken.isEmpty)
                    .opacity(trimmedToken.isEmpty ? 0.35 : 1)
                TextAction(title: "ABBRECHEN") { dismiss() }
                    .foregroundStyle(Theme.muted)
                Spacer()
                if finder.hasToken {
                    TextAction(title: "TOKEN ENTFERNEN") {
                        finder.removeToken()
                        dismiss()
                    }
                    .foregroundStyle(Theme.muted)
                }
            }
            .font(Theme.label())
            .foregroundStyle(.white)

            Text("Der Token wird nur im Schlüsselbund dieses Macs gespeichert.")
                .font(Theme.label(9))
                .foregroundStyle(Theme.faint)
        }
        .padding(32 * ui)
        .frame(width: 480 * ui)
        .background(Theme.background)
        .preferredColorScheme(.dark)
    }

    private func save() {
        guard !trimmedToken.isEmpty else { return }
        finder.setToken(trimmedToken)
        dismiss()
        onSave()
    }
}
