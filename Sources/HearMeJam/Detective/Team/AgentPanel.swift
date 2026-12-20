import SwiftUI

/// Knopf oben rechts im DETECTIVE-Bereich (drei Regler). Ein Klick öffnet die Übersicht aller Agenten.
struct AgentsButton: View {
    @State private var showsPanel = false
    @State private var hovering = false

    var body: some View {
        Button { showsPanel.toggle() } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 13 * ui, weight: .medium))
                .foregroundStyle(hovering || showsPanel ? Color.white : Theme.muted)
                .frame(width: 44 * ui, height: 28 * ui)
                .overlay(Capsule().strokeBorder(hovering || showsPanel ? Theme.muted : Theme.faint, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .help("Agenten ein- und ausschalten")
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.2), value: hovering)
        .popover(isPresented: $showsPanel, arrowEdge: .bottom) {
            AgentPanel()
        }
    }
}

/// Übersicht aller Agenten: ein Klick auf einen Agenten schaltet ihn ein oder aus
struct AgentPanel: View {
    @ObservedObject private var team = AgentTeam.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("AGENTEN").foregroundStyle(.white)
                Spacer()
                Text("\(team.active.count) / \(Agent.allCases.count) AKTIV").foregroundStyle(Theme.muted)
            }
            .font(Theme.label())
            .padding(.vertical, 12 * ui)

            ForEach(Agent.allCases) { agent in
                Hairline()
                AgentRow(agent: agent, isActive: team.isActive(agent)) {
                    team.toggle(agent)
                }
            }
        }
        .padding(.horizontal, 16 * ui)
        .padding(.bottom, 4 * ui)
        .frame(width: 220 * ui)
        .preferredColorScheme(.dark)
    }
}

/// Eine Zeile der Übersicht: Name des Agenten und Schalter
private struct AgentRow: View {
    let agent: Agent
    let isActive: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack {
                Text(agent.name)
                    .font(Theme.label(11))
                    .foregroundStyle(isActive ? Color.white : Theme.muted)
                Spacer()
                OnOffSwitch(isOn: isActive)
            }
            .padding(.vertical, 10 * ui)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isActive ? "\(agent.name) ausschalten" : "\(agent.name) einschalten")
    }
}
