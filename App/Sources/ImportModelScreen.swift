import SDCatalog
import SDCore
import SDDiagnostics
import SDExport
import SDParametric
import SDRender
import SDUIKit
import SwiftUI
import UniformTypeIdentifiers

/// Turns a 3D file into something that can be placed, with its real size.
struct ImportModelScreen: View {
    let onDone: (OwnPiece) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.units) private var units
    @Environment(AppModel.self) private var app
    @State private var choosesFile = false
    @State private var step = Step.start
    @State private var name = ""
    @State private var category = CatalogItem.Category.decor
    @State private var mount = CatalogItem.Mount.floor
    @State private var turn = PreparedModel.Turn()
    @State private var size = SIMD3<Double>(1, 1, 1)
    @State private var keepsShape = true
    @State private var picture: CGImage?
    @State private var request: LengthRequest?

    private enum Step {
        case start, reading
        case failed(LocalizedStringKey)
        case ready(PreparedModel)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .start:
                    ContentUnavailableView {
                        Label("Choose a File", systemImage: "cube")
                    } description: {
                        Text("USDZ, GLB, OBJ or STL. The model stays on this phone.")
                    } actions: {
                        chooseButton
                    }
                case .reading: ProgressView("Reading the Model…")
                case .failed(let reason):
                    ContentUnavailableView {
                        Label("That Didn't Work", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(reason)
                    } actions: {
                        chooseButton
                    }
                case .ready(let model): form(model)
                }
            }
            .navigationTitle("Import 3D Model")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if case .ready(let model) = step {
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { save(model) } }
                }
            }
            .fileImporter(isPresented: $choosesFile, allowedContentTypes: [.threeDContent, .data]) { result in
                if case .success(let url) = result { Task { await read(url) } }
            }
            .sheet(item: $request) { LengthSheet(request: $0) }
        }
        .interactiveDismissDisabled()
        .task { await readSample() }
    }

    private var chooseButton: some View {
        Button("Choose File") { choosesFile = true }.buttonStyle(.borderedProminent)
    }

    private func form(_ model: PreparedModel) -> some View {
        Form {
            Section {
                ZStack {
                    Color.clear
                    if let picture {
                        Image(decorative: picture, scale: 1).resizable().scaledToFit()
                    } else {
                        ProgressView()
                    }
                }
                .frame(height: 240)
                .accessibilityElement()
                .accessibilityLabel("The model")
                .accessibilityIdentifier(picture == nil ? "model-waiting" : "model-picture")
                HStack {
                    Button("Turn", systemImage: "rotate.right") { change(model) { $0.around += 1 } }
                        .frame(maxWidth: .infinity)
                    Button("Tip Over", systemImage: "arrow.turn.down.left") {
                        change(model) { $0.forward += 1 }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderless)
            } footer: {
                Text("Turn it until it stands upright and its front looks at you.")
            }
            .listRowBackground(Color(.secondarySystemBackground))
            Section {
                TextField("Name", text: $name)
                Picker("Group", selection: $category) {
                    ForEach(CatalogItem.Category.allCases.filter { $0 != .connections }, id: \.self) {
                        Text($0.title).tag($0)
                    }
                }
                Picker("Goes On", selection: $mount) {
                    Text("Floor").tag(CatalogItem.Mount.floor)
                    Text("Wall").tag(CatalogItem.Mount.wall)
                    Text("Ceiling").tag(CatalogItem.Mount.ceiling)
                    Text("Furniture").tag(CatalogItem.Mount.surface)
                }
            }
            Section {
                row("Width", 0)
                row("Depth", 2)
                row("Height", 1)
                Toggle("Keep Proportions", isOn: $keepsShape)
            } header: {
                Text("Size")
            } footer: {
                Text("Files often have the wrong size. Compare it with the maker's page.")
            }
        }
        .task(id: PictureRequest(turn: turn, size: size, mount: mount)) {
            let piece = piece(model)
            let work = Task.detached(priority: .userInitiated) { piece.picture(side: 640) }
            let image = await work.value
            if !Task.isCancelled { picture = image }
        }
    }

    private struct PictureRequest: Equatable {
        let turn: PreparedModel.Turn
        let size: SIMD3<Double>
        let mount: CatalogItem.Mount
    }

    private func row(_ title: LocalizedStringKey, _ axis: Int) -> some View {
        Button {
            request = .init(title: title, current: size[axis], scale: .small) { new in
                guard new > 0.001 else { return }
                if keepsShape {
                    size *= new / size[axis]
                } else {
                    size[axis] = new
                }
            }
        } label: {
            LabeledContent(title, value: units.smallLength(size[axis]))
        }
        .tint(.primary)
    }

    /// Turns the model and its size with it.
    private func change(_ model: PreparedModel, _ edit: (inout PreparedModel.Turn) -> Void) {
        let scale = size / pointwiseMax(model.extent(turn), SIMD3(repeating: 1e-9))
        edit(&turn)
        // Stretched sides would end up in the wrong place, so those start again.
        let isEven = scale.max() - scale.min() < 0.01 * scale.max()
        size = model.extent(turn) * (isEven ? scale.x : scale.sum() / 3)
    }

    private func piece(_ model: PreparedModel, id: UUID = UUID()) -> OwnPiece {
        let elevation: Double =
            switch mount {
            case .floor: 0
            case .wall: max(1.5 - size.y / 2, 0)
            case .ceiling: max(2.5 - size.y, 0)
            case .surface: 0.75
            }
        return model.piece(
            id: id, name: name.isEmpty ? String(localized: "My Model") : name, category: category,
            mount: mount, elevation: elevation, turn: turn, size: size)
    }

    private func save(_ model: PreparedModel) {
        let piece = piece(model)
        guard app.addPiece(piece) else { return }
        onDone(piece)
        dismiss()
    }

    // MARK: Reading

    private func read(_ url: URL) async {
        step = .reading
        picture = nil
        do {
            let model = try await Self.prepare(url)
            turn = .init()
            size = model.extent * model.likelyScale
            name = url.deletingPathExtension().lastPathComponent.replacing("_", with: " ")
            step = .ready(model)
            Log.info(.storage, "3D model read, \(model.triangleCount) triangles kept")
        } catch {
            Log.error(.storage, "3D model not read: \(error)")
            step = .failed(Self.reason(error))
        }
    }

    @concurrent private static func prepare(_ url: URL) async throws -> PreparedModel {
        let isOpen = url.startAccessingSecurityScopedResource()
        defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
        return try PreparedModel(ModelFile.read(url))
    }

    private static func reason(_ error: any Error) -> LocalizedStringKey {
        switch error as? RawModel.ReadError {
        case .packed("gltf"):
            "This kind of file comes in several parts. Look for the same model as GLB or USDZ."
        case .packed:
            "This file is compressed in a way SpaceDraft can't read. Look for another download of it."
        case .tooLarge: "This model has too many details for a phone. Look for a simpler one."
        case .empty: "There is no shape in this file."
        case .unreadable, nil: "SpaceDraft can't read this file."
        }
    }

    /// The UI tests can't choose files. They get a sofa that the app itself wrote as USDZ.
    private func readSample() async {
        guard ProcessInfo.processInfo.arguments.contains("--sample-model"), case .start = step,
            let sofa = Catalog.item("sofa-2")
        else { return }
        let url = URL.temporaryDirectory.appending(path: "Sample_Sofa.usdz")
        do {
            try USDWriter.write(ExportModel(sofa), to: url)
            await read(url)
        } catch {
            step = .failed("The sample could not be written.")
        }
    }
}
