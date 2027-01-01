import SDAR
import SDCapture
import SDCore
import SDDiagnostics
import SDRender
import SwiftUI

/// Feasibility tests that only a real phone can run. See docs/DEVICE_TEST_CHECKLIST.md.
struct DeviceLabView: View {
    @Environment(AppModel.self) private var model
    @State private var stressMode: StressSceneView.Mode?

    private var report: LabReport { model.lab.report }

    var body: some View {
        List {
            environmentSection
            #if !targetEnvironment(simulator)
                Section("1. Scan two rooms") {
                    NavigationLink("Scan Test") { ScanLabView(store: model.lab) }
                    ForEach(report.scan, id: \.index) { scan in ScanResultRow(scan: scan) }
                    if let merge = report.merge {
                        LabeledContent(
                            "Merged", value: merge.error ?? "\(merge.rooms) rooms, \(merge.walls) walls")
                    }
                }
                Section("2. AR") {
                    NavigationLink("Occlusion Test") { ARLabScreen(store: model.lab, usesWorldMap: false) }
                    NavigationLink("Find My Room Again") { ARLabScreen(store: model.lab, usesWorldMap: true) }
                        .disabled(!model.lab.hasWorldMap)
                    ForEach(report.relocalization, id: \.date) { attempt in
                        LabeledContent(
                            attempt.date.formatted(date: .abbreviated, time: .shortened),
                            value: attempt.seconds.map {
                                "\($0.formatted(.number.precision(.fractionLength(1)))) s"
                            }
                                ?? "Not found")
                    }
                }
            #endif
            Section("3. Frame rate") {
                ForEach(StressSceneView.Mode.allCases) { mode in
                    Button(mode.title) { stressMode = mode }
                }
                ForEach(report.performance, id: \.scene) { result in
                    LabeledContent(
                        result.scene,
                        value:
                            "\(Int(result.stats.averageFPS)) fps, low \(Int(result.stats.onePercentLowFPS))")
                }
            }
        }
        .navigationTitle("Device Lab")
        .task { model.lab.update { $0.environment = DeviceEnvironment.current() } }
        .fullScreenCover(item: $stressMode) { mode in
            StressSceneView(mode: mode) { stats in
                if let stats {
                    model.lab.update { report in
                        report.performance.removeAll { $0.scene == mode.title }
                        report.performance.append(.init(scene: mode.title, stats: stats))
                    }
                }
                stressMode = nil
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder private var environmentSection: some View {
        if let environment = report.environment {
            Section("This phone") {
                LabeledContent("Model", value: environment.deviceModel)
                LabeledContent("iOS", value: environment.systemVersion)
                LabeledContent("RoomPlan", value: environment.roomPlanSupported ? "Yes" : "No")
                LabeledContent("LiDAR mesh", value: environment.meshSupported ? "Yes" : "No")
                LabeledContent(
                    "LiveContainer",
                    value: environment.likelyInsideLiveContainer ? "Detected" : "Not detected")
            }
        }
    }
}

private struct ScanResultRow: View {
    let scan: LabReport.RoomScan

    var body: some View {
        let meshes = max(scan.meshAnchorsBeforeReapply, scan.meshAnchorsAfterReapply)
        let depth = scan.depthSeenBeforeReapply || scan.depthSeenAfterReapply
        LabeledContent(
            "Room \(scan.index)",
            value: scan.error ?? "\(scan.walls) walls, mesh \(meshes), depth \(depth ? "yes" : "no")")
    }
}

#if !targetEnvironment(simulator)
    private struct ScanLabView: View {
        @Environment(\.dismiss) private var dismiss
        @State private var controller: ScanLabController

        init(store: LabStore) { _controller = State(initialValue: ScanLabController(store: store)) }

        var body: some View {
            CaptureView(controller: controller)
                .ignoresSafeArea()
                .safeAreaInset(edge: .bottom) { controls.padding() }
                .navigationBarBackButtonHidden(controller.phase != .ready)
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
                .onDisappear {
                    UIApplication.shared.isIdleTimerDisabled = false
                    controller.close()
                }
        }

        private var controls: some View {
            VStack(spacing: 12) {
                if let error = controller.lastError {
                    Text(error)
                        .font(.footnote)
                        .padding(8)
                        .background(.regularMaterial, in: .rect(cornerRadius: 8))
                }
                HStack {
                    switch controller.phase {
                    case .ready:
                        Button(
                            controller.roomCount == 0
                                ? "Start Room 1" : "Start Room \(controller.roomCount + 1)"
                        ) {
                            controller.startRoom()
                        }
                        if controller.roomCount > 1 {
                            Button("Merge Rooms") { controller.mergeRooms() }
                        }
                    case .scanning:
                        Button("Finish Room") { controller.finishRoom() }
                    case .processing:
                        ProgressView("Processing")
                    case .merging:
                        ProgressView("Merging")
                    }
                }
                .buttonStyle(.glassProminent)
            }
        }
    }

    private struct CaptureView: UIViewRepresentable {
        let controller: ScanLabController
        func makeUIView(context: Context) -> UIView { controller.captureView }
        func updateUIView(_ view: UIView, context: Context) {}
    }

    private struct ARLabScreen: View {
        let store: LabStore
        let usesWorldMap: Bool
        @Environment(\.dismiss) private var dismiss
        @State private var controller = ARLabController()
        @State private var hiddenByRoom = false
        @State private var hiddenByPeople = false

        var body: some View {
            ARLabView(controller: controller)
                .safeAreaInset(edge: .bottom) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(statusText).font(.headline)
                        if !usesWorldMap { occlusionControls }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: .rect(cornerRadius: 20))
                    .padding()
                }
                .task {
                    await controller.run(worldMap: usesWorldMap ? store.worldMapURL : nil)
                    if usesWorldMap { recordRelocalization() }
                }
                .onDisappear { Task { await controller.stop() } }
        }

        @ViewBuilder private var occlusionControls: some View {
            Button("Place Box Ahead") { controller.placeBox() }
                .buttonStyle(.glassProminent)
                .disabled(!controller.canPlaceBox)
            Toggle("Walls or furniture hide the box", isOn: $hiddenByRoom)
            Toggle("A person in front hides the box", isOn: $hiddenByPeople)
            Button("Save Answers") {
                store.update {
                    $0.occlusion = .init(hiddenByRoom: hiddenByRoom, hiddenByPeople: hiddenByPeople)
                }
                dismiss()
            }
        }

        private var statusText: String {
            switch controller.status {
            case .starting: "Move the phone slowly"
            case .relocalizing: "Point at the room you scanned"
            case .tracking(let seconds):
                usesWorldMap
                    ? "Found in \(seconds.formatted(.number.precision(.fractionLength(1)))) s" : "Tracking"
            case .timedOut: "Not found after one minute"
            case .failed(let message): message
            }
        }

        private func recordRelocalization() {
            switch controller.status {
            case .tracking(let seconds):
                store.update { $0.relocalization.append(.init(date: .now, seconds: seconds)) }
            case .timedOut:
                store.update { $0.relocalization.append(.init(date: .now, seconds: nil)) }
            case .starting, .relocalizing, .failed: break
            }
        }
    }
#endif
