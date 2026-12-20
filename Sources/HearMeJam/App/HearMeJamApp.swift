import SwiftUI

@main
struct HearMeJamApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

/// Fenster schließen beendet die App; Aufnahmen sind nur temporär und werden beim Start
/// (falls die App zuletzt abgestürzt ist) und beim Beenden gelöscht
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AudioRecorder.deleteAllRecordings()
        VideoSource.deleteAll()
        // Mikrofon läuft wie in einer DAW, solange die App offen ist
        Microphone.shared.activate()
        // Whisper-Modell schon im Hintergrund laden, damit die erste Aufnahme nicht warten muss
        Task { try? await WhisperEngine.shared.prepare() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        AudioRecorder.deleteAllRecordings()
        VideoSource.deleteAll()
    }
}
