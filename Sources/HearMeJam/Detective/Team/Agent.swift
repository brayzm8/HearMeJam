import Foundation

/// Die Agenten im DETECTIVE-Bereich. Jeder hat eine eigene Spezialität; zusammen sollen sie
/// den Song möglichst schnell und sicher finden.
///
/// Ein neuer Agent bekommt hier einen eigenen Fall mit Namen und einen eigenen Ordner neben
/// TextAgent/. In der Übersicht (AgentPanel) erscheint er dann automatisch.
enum Agent: String, CaseIterable, Identifiable {
    /// Erkennt den Song am gesungenen Text (siehe TextAgent)
    case text

    var id: String { rawValue }

    var name: String {
        switch self {
        case .text: return "TEXT"
        }
    }
}

/// Welche Agenten eingeschaltet sind. Bleibt über App-Neustarts erhalten.
/// Gespeichert werden die ausgeschalteten – so ist ein neu hinzugekommener Agent anfangs an.
@MainActor
final class AgentTeam: ObservableObject {
    static let shared = AgentTeam()

    @Published private(set) var disabled: Set<Agent>
    private static let storageKey = "disabledAgents"

    private init() {
        let saved = UserDefaults.standard.stringArray(forKey: Self.storageKey) ?? []
        disabled = Set(saved.compactMap(Agent.init(rawValue:)))
    }

    /// Eingeschaltete Agenten in der Reihenfolge der Übersicht
    var active: [Agent] {
        Agent.allCases.filter { isActive($0) }
    }

    func isActive(_ agent: Agent) -> Bool {
        !disabled.contains(agent)
    }

    func toggle(_ agent: Agent) {
        if disabled.remove(agent) == nil { disabled.insert(agent) }
        UserDefaults.standard.set(disabled.map(\.rawValue).sorted(), forKey: Self.storageKey)
    }
}
