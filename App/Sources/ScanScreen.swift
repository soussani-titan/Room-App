import SDCapture
import SDCatalog
import SDCore
import SDDesign
import SDPersistence
import SDScan
import SDSolve
import SDUIKit
import SwiftUI

/// Scans a whole home, room by room.
struct ScanScreen: View {
    static var isSupported: Bool { ScanController.isSupported }

    let store: ScanStore
    /// The home as it is now. New rooms are added to it.
    let project: Project
    /// The room to scan again. Nil for new rooms.
    var replacing: Room?
    /// - Parameter addsFurniture: false when the user only wants the rooms.
    let onFinish: (_ home: ScannedHome, _ built: ScanStore.Built, _ addsFurniture: Bool) -> Void

    @AppStorage("splitsAtDoorways") private var splitsAtDoorways = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: ScanController?
    @State private var confirmsClose = false
    @State private var confirmsStartOver = false
    @State private var addsFurniture = true

    private var home: Building { project.building }

    var body: some View {
        Group {
            if let controller {
                if controller.flow.phase == .finished, let result = controller.result {
                    summary(result, controller)
                } else {
                    scanner(controller)
                }
            } else {
                ProgressView()
            }
        }
        .task {
            guard controller == nil, let driver = ScanController.makeDriver() else { return }
            let new = ScanController(
                store: store, driver: driver, project: project, replacing: replacing?.id,
                splitsAtDoorways: splitsAtDoorways)
            controller = new
            new.begin()
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            controller?.end()
        }
        .onChange(of: scenePhase) { if scenePhase == .background { controller?.send(.interrupted) } }
        .sensoryFeedback(.success, trigger: controller?.flow.readyCount) { old, new in
            (new ?? 0) > (old ?? 0)
        }
        .confirmationDialog("Stop scanning?", isPresented: $confirmsClose, titleVisibility: .visible) {
            Button("Stop", role: .destructive) { dismiss() }
        } message: {
            Text("The room you are scanning now is lost. Finished rooms are kept.")
        }
        .confirmationDialog(
            "Delete all scanned rooms?", isPresented: $confirmsStartOver, titleVisibility: .visible
        ) {
            Button("Delete and Start Over", role: .destructive) { controller?.startOver() }
        } message: {
            Text("This can't be undone. The new scan replaces your plan.")
        }
    }

    // MARK: Scanning

    private func scanner(_ controller: ScanController) -> some View {
        VStack(spacing: 0) {
            CaptureView(view: controller.view)
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .top) { banner(controller) }
            panel(controller)
        }
        .background(.background)
    }

    private func banner(_ controller: ScanController) -> some View {
        HStack(alignment: .top) {
            Button("Close", systemImage: "xmark") {
                if controller.flow.phase == .scanning { confirmsClose = true } else { dismiss() }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            Spacer(minLength: 12)
            if let text = message(controller) {
                Text(text)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: .rect(cornerRadius: 18))
                    .accessibilityIdentifier("scan-message")
            }
            Spacer(minLength: 12)
            // Keeps the message centred.
            Color.clear.frame(width: 44, height: 44)
        }
        .padding()
        .animation(.default, value: message(controller))
    }

    private func panel(_ controller: ScanController) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                PlanThumbnail(building: controller.preview).frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Group {
                        if let replacing {
                            Text("Scanning \(replacing.name) again")
                        } else {
                            Text("^[\(controller.flow.readyCount) room](inflect: true) done")
                        }
                    }
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    if controller.saveFailed {
                        Label(
                            "Storage is full. New rooms aren't saved.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .foregroundStyle(.red)
                    } else if controller.flow.isProcessing {
                        Label("Processing the last room", systemImage: "gearshape.2")
                    } else if let part = controller.flow.current {
                        Text(
                            "This room: \(Duration.seconds(part.seconds).formatted(.time(pattern: .minuteSecond)))"
                        )
                        .monospacedDigit()
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            if let text = Self.lossText(controller.flow.loss) {
                Label(text, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("scan-loss")
            }
            if controller.flow.phase == .scanning, let text = Self.seenText(controller.seen) {
                Text("Found: \(text)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("scan-seen")
            }
            buttons(controller)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
        }
        .padding()
    }

    @ViewBuilder private func buttons(_ controller: ScanController) -> some View {
        let flow = controller.flow
        HStack(spacing: 12) {
            switch flow.phase {
            case .locating:
                if replacing == nil, !flow.parts.isEmpty {
                    Button("Start Over") { confirmsStartOver = true }.buttonStyle(.bordered)
                    finishButton(controller)
                } else {
                    ProgressView()
                }
            case .scanning:
                Button("Pause", systemImage: "pause.fill") { controller.send(.pauseTapped) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                if replacing == nil {
                    Button("Next Room") { controller.send(.nextRoomTapped) }.buttonStyle(.bordered)
                }
                finishButton(controller)
            case .closing:
                ProgressView()
            case .paused(let reason):
                if reason == .positionLost {
                    if replacing == nil {
                        Button("Start Over") { confirmsStartOver = true }.buttonStyle(.bordered)
                    }
                } else {
                    Button("Continue") { controller.send(.resumeTapped) }
                        .buttonStyle(.bordered)
                        .disabled(flow.heat == .critical)
                }
                finishButton(controller)
            case .finishing, .finished:
                ProgressView("Building your home")
            }
        }
    }

    private func finishButton(_ controller: ScanController) -> some View {
        Button("Finish") { controller.send(.finishTapped) }
            .buttonStyle(.borderedProminent)
            .disabled(controller.flow.parts.isEmpty)
    }

    private func message(_ controller: ScanController) -> LocalizedStringKey? {
        if case .paused(let reason) = controller.flow.phase {
            return switch reason {
            case .user: "Paused. Stay close to where you stopped."
            case .heat: "The phone is too hot. Let it cool down, then continue."
            case .interruption: "The scan was interrupted. Finished rooms are saved."
            case .problem(.tracking):
                "The phone lost its position. Go back to a finished room, then continue."
            case .problem(.tooLarge): "This room is too large for one scan. Continue with the rest of it."
            case .problem(.tooHot): "The phone is too hot. Let it cool down, then continue."
            case .problem(.unsupported), .problem(.other):
                "Scanning stopped unexpectedly. Finished rooms are saved."
            case .positionLost: "New rooms can't be lined up with the earlier ones. Finish, or start over."
            }
        }
        return switch controller.tip {
        case .findPosition: "Move the phone slowly"
        case .findPositionAgain: "Look around slowly until the phone knows where it is"
        case .cooling: "The phone is too hot. Let it cool down."
        case .gettingHot: "The phone is getting hot. Take a break after this room."
        case .trackingLost: "Position lost. Point back at where you were."
        case .plainWalls: "Plain walls are hard to follow. Keep a door, window or corner in view."
        case .showCorners: "Point at the corners where walls meet the floor and ceiling"
        case .longRoom: "This room is taking long. Finish it soon for the best accuracy."
        case .keepGoing:
            replacing != nil
                ? "Go around the whole room, then tap Finish"
                : splitsAtDoorways ? "Walk to the next room when this one is complete" : nil
        }
    }

    // MARK: Result

    private func summary(_ scanned: ScannedHome, _ controller: ScanController) -> some View {
        let result = scanned.assembly
        return NavigationStack {
            if result.building.isEmpty {
                ContentUnavailableView {
                    Label("No Rooms Found", systemImage: "square.dashed")
                } description: {
                    VStack(spacing: 12) {
                        if let text = Self.lossText(controller.flow.loss) { Text(text) }
                        Text(
                            "Go around each room slowly, keeping the walls in view. What was scanned is kept and tried again with Continue Scan. Share Diagnostics in Settings shows what went wrong."
                        )
                    }
                } actions: {
                    Button("Close") { dismiss() }.buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    Section {
                        PlanThumbnail(building: result.building).frame(height: 220)
                        LabeledContent("Rooms", value: "\(result.building.roomCount)")
                        LabeledContent("Floor Area", value: units.area(result.building.area))
                        let open = result.building.floors.flatMap(\.walls).count { $0.kind == .open }
                        if open > 0 { LabeledContent("Open Sides Between Areas", value: "\(open)") }
                    } footer: {
                        Text(
                            "Sizes are estimates. Measure before you order anything."
                        )
                    }
                    if !scanned.furniture.isEmpty {
                        Section {
                            Toggle("Add Furniture to the Plan", isOn: $addsFurniture)
                            ForEach(Self.counts(scanned.furniture), id: \.name) { piece in
                                LabeledContent(piece.name, value: "\(piece.count)")
                            }
                            .foregroundStyle(addsFurniture ? .primary : .secondary)
                        } header: {
                            Text("Furniture Found")
                        } footer: {
                            Text(
                                "Each piece has the size, height and angle the scan saw. Select one to change what it is, or to remove it."
                            )
                        }
                    }
                    let notes = notes(result.issues)
                    if !notes.isEmpty {
                        Section("Worth Checking") { ForEach(notes, id: \.self) { Text($0) } }
                    }
                }
                .navigationTitle("Scan Complete")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Open Home") {
                            if let outcome = controller.outcome { onFinish(scanned, outcome, addsFurniture) }
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private static func counts(_ items: [PlacedItem]) -> [(name: String, count: Int)] {
        Dictionary(items.map { ($0.name, 1) }, uniquingKeysWith: +).map { ($0.key, $0.value) }
            .sorted { $0.name < $1.name }
    }

    private func notes(_ issues: [HomeAssembler.Issue]) -> [String] {
        func name(_ id: Room.ID) -> String {
            home.floors.flatMap(\.rooms).first { $0.id == id }?.name ?? String(localized: "another room")
        }
        var notes: [String] = []
        var counts = (unusable: 0, overlapping: 0, open: 0, curved: 0, dropped: 0, unfit: 0, measures: 0)
        for issue in issues {
            switch issue {
            case .unusableRoom: counts.unusable += 1
            case .overlappingRooms: counts.overlapping += 1
            case .openSide: counts.open += 1
            case .curvedWall: counts.curved += 1
            case .openingDropped: counts.dropped += 1
            case .roomInTheWay(_, let other):
                notes.append(
                    String(
                        localized:
                            "A new room covers part of \(name(other)) and was left out. To replace \(name(other)), scan it again from the plan."
                    ))
            case .roomDoesNotFit: counts.unfit += 1
            case .measurementDropped: counts.measures += 1
            }
        }
        return notes
            + [
                (counts.unusable, String(localized: "Parts with too few walls to use: \(counts.unusable)")),
                (
                    counts.overlapping,
                    String(localized: "Some rooms overlap, so their walls may be out of place.")
                ),
                (counts.open, String(localized: "Rooms with a side where no wall was found: \(counts.open)")),
                (counts.curved, String(localized: "Curved walls are shown straight.")),
                (
                    counts.dropped,
                    String(localized: "Doors or windows that could not be placed: \(counts.dropped)")
                ),
                (
                    counts.unfit,
                    String(
                        localized: "Rooms left out because their walls don't meet the others: \(counts.unfit)"
                    )
                ),
                (
                    counts.measures,
                    String(localized: "Tape measures removed because their wall is gone: \(counts.measures)")
                ),
            ].filter { $0.0 > 0 }.map(\.1)
    }
}

// MARK: What was found and what was lost

extension ScanScreen {
    fileprivate static func lossText(_ loss: ScanFlow.Loss?) -> String? {
        switch loss {
        case .tooShort: String(localized: "The last room was too short to keep. Stay for at least 5 seconds.")
        case .noWalls: String(localized: "No walls were found in the last room. Scan it again.")
        case .unreadable(let reason):
            String(localized: "The last room could not be processed: \(reason)")
        case nil: nil
        }
    }

    fileprivate static func seenText(_ seen: Seen) -> String? {
        guard seen != Seen() else { return nil }
        var parts: [String] = []
        if seen.walls > 0 { parts.append(counted("^[\(seen.walls) wall](inflect: true)")) }
        if seen.doors > 0 { parts.append(counted("^[\(seen.doors) door](inflect: true)")) }
        if seen.windows > 0 { parts.append(counted("^[\(seen.windows) window](inflect: true)")) }
        parts += seen.furniture.sorted { $0.key < $1.key }.map { category, count in
            count > 1 ? "\(count) × \(name(of: category))" : name(of: category)
        }
        return parts.formatted(.list(type: .and))
    }

    private static func counted(_ text: String.LocalizationValue) -> String {
        String(AttributedString(localized: text).characters)
    }

    private static func name(of category: String) -> String {
        switch category {
        case "storage": String(localized: "cabinet")
        case "refrigerator": String(localized: "fridge")
        case "piano": String(localized: "piano")
        case "stove": String(localized: "stove")
        case "bed": String(localized: "bed")
        case "sink": String(localized: "sink")
        case "washerDryer": String(localized: "washing machine")
        case "toilet": String(localized: "toilet")
        case "bathtub": String(localized: "bathtub")
        case "oven": String(localized: "oven")
        case "dishwasher": String(localized: "dishwasher")
        case "table": String(localized: "table")
        case "sofa": String(localized: "sofa")
        case "chair": String(localized: "chair")
        case "fireplace": String(localized: "fireplace")
        case "television": String(localized: "TV")
        case "stairs": String(localized: "stairs")
        default: category
        }
    }
}

private struct CaptureView: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ view: UIView, context: Context) {}
}
