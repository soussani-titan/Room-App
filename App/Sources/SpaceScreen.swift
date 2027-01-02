import SDCore
import SDDesign
import SDRender
import SDUIKit
import SwiftUI

/// What doesn't fit or is too narrow, with each place on the plan.
struct SpaceScreen: View {
    let session: ProjectSession
    let floor: Floor
    @Binding var isMarked: Bool
    /// Closes this screen and selects something to move.
    let onMove: (PlacedItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @Environment(\.accessibilityReduceMotion) private var isCalm
    /// Nil until they are there.
    @State private var findings: [Finding]?
    @State private var chosen: Finding?

    private var shownFloor: Floor { chosen.flatMap { session.floor($0.floor) } ?? floor }

    var body: some View {
        NavigationStack {
            List {
                if let findings {
                    if findings.isEmpty {
                        Section {
                            Label {
                                Text(
                                    "Everything fits, every door opens, and there is enough space everywhere."
                                )
                            } icon: {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            }
                        }
                    } else {
                        Section { Toggle("Show on Plan and in 3D", isOn: $isMarked) }
                    }
                    ForEach(Finding.Severity.allCases, id: \.self) { severity in
                        section(severity, findings.filter { $0.severity == severity })
                    }
                    sources(findings)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .listSectionSpacing(.compact)
            .safeAreaInset(edge: .top, spacing: 0) {
                SpacePlan(
                    shownFloor, session.project.items, findings ?? [], chosen: chosen,
                    wells: session.wells()
                )
                .frame(height: 260)
                .background(.bar)
                .onTapGesture { chosen = nil }
            }
            .navigationTitle("Space Check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task {
            let project = session.project
            findings = await Task.detached { DesignChecker.findings(in: project) }.value
        }
        .sensoryFeedback(.selection, trigger: chosen?.id)
    }

    @ViewBuilder private func section(_ severity: Finding.Severity, _ findings: [Finding]) -> some View {
        if !findings.isEmpty {
            Section(severity.title) {
                ForEach(findings) { finding in
                    row(finding)
                    if finding.id == chosen?.id, let item = session.items(Set(finding.items.prefix(1))).first
                    {
                        Button(
                            "Select \(item.name)", systemImage: "arrow.up.and.down.and.arrow.left.and.right"
                        ) {
                            dismiss()
                            onMove(item)
                        }
                    }
                }
            }
        }
    }

    private func row(_ finding: Finding) -> some View {
        Button {
            withAnimation(isCalm ? nil : .default) { chosen = finding.id == chosen?.id ? nil : finding }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: finding.kind.systemImage)
                    .foregroundStyle(finding.severity.color)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(finding.title)
                    Text(finding.detail(units)).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if let room = session.floor(finding.floor)?.rooms.first(where: { $0.id == finding.room }) {
                    Text(room.name).font(.caption).foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(finding.id == chosen?.id ? Color.accentColor.opacity(0.12) : nil)
        .accessibilityAddTraits(finding.id == chosen?.id ? .isSelected : [])
    }

    @ViewBuilder private func sources(_ findings: [Finding]) -> some View {
        let used = findings.compactMap(\.guidance).reduce(into: [Guidance]()) { list, guidance in
            if !list.contains(where: { $0.source == guidance.source }) { list.append(guidance) }
        }
        Section {
            if !used.isEmpty {
                DisclosureGroup("Where the Numbers Come From") {
                    ForEach(used, id: \.source) { guidance in
                        if let link = guidance.link.flatMap(URL.init) {
                            Link(guidance.source, destination: link)
                        } else {
                            Text(guidance.source)
                        }
                    }
                    .font(.footnote)
                }
            }
        } footer: {
            Text("This is advice for comfort, not a building code. Sizes come from a scan.")
        }
    }
}

extension Finding.Severity {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .problem: "Doesn't Work"
        case .tight: "Tight"
        case .hint: "Worth Knowing"
        }
    }

    fileprivate var color: Color {
        switch self {
        case .problem: .red
        case .tight: .orange
        case .hint: .secondary
        }
    }
}

extension Finding.Kind {
    fileprivate var systemImage: String {
        switch self {
        case .overlap: "square.on.square"
        case .wall: "square.righthalf.filled"
        case .height: "arrow.up.to.line"
        case .door, .doorway: "door.left.hand.open"
        case .window: "window.vertical.closed"
        case .walkway: "figure.walk"
        case .front: "arrow.up.left.and.arrow.down.right"
        case .seat: "chair"
        case .bedside: "bed.double"
        case .toiletSide: "toilet"
        case .triangle: "triangle"
        case .screen: "tv"
        case .stairs, .steps: "stairs"
        case .connection: "powerplug"
        }
    }
}
