import SDCore
import SDUIKit
import SwiftUI

struct LibraryView: View {
    enum SortOrder: String, CaseIterable, Identifiable {
        case recent, name, size
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .recent: "Last Modified"
            case .name: "Name"
            case .size: "Size"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @AppStorage("librarySort") private var sortOrder = SortOrder.recent
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var path: [Project.ID] = []
    @State private var search = ""
    @State private var isNaming = false
    @State private var renaming: Project?
    @State private var name = ""
    @State private var showsSettings = false

    private var visibleProjects: [Project] {
        let found =
            search.isEmpty
            ? model.projects : model.projects.filter { $0.name.localizedStandardContains(search) }
        return switch sortOrder {
        case .recent: found
        case .name: found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .size: found.sorted { $0.building.area > $1.building.area }
        }
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $path) {
            Group {
                if model.projects.isEmpty {
                    empty
                } else {
                    list
                }
            }
            .navigationTitle("Projects")
            .navigationDestination(for: Project.ID.self) { ProjectView(id: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("New Project", systemImage: "plus") {
                        Button("New Home", systemImage: "camera.metering.matrix") { startNaming() }
                        demoButtons
                    }
                }
            }
        }
        .onChange(of: path) { if path.isEmpty { model.reload() } }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .fullScreenCover(isPresented: .init(get: { !hasSeenOnboarding }, set: { hasSeenOnboarding = !$0 })) {
            OnboardingView { hasSeenOnboarding = true }
        }
        .alert("New Project", isPresented: $isNaming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Create") { show(model.createProject(named: name)) }
        }
        .alert("Rename Project", isPresented: .init(presenting: $renaming), presenting: renaming) { project in
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { model.rename(project, to: name) }
        }
        .alert(
            "Something went wrong", isPresented: .init(presenting: $model.errorMessage),
            actions: { Button("OK") {} }, message: { Text(model.errorMessage ?? "") }
        )
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No Projects Yet", systemImage: "square.split.bottomrightquarter")
        } description: {
            Text("Scan your home, or open a demo home to look around.")
        } actions: {
            Button("New Project") { startNaming() }
                .buttonStyle(.borderedProminent)
            Menu("Open a Demo Home") { demoButtons }
        }
    }

    private var demoButtons: some View {
        ForEach(DemoHome.allCases) { demo in
            Button(demo.title, systemImage: "house") { show(model.open(demo)) }
        }
    }

    private var list: some View {
        List {
            ForEach(visibleProjects) { project in
                NavigationLink(value: project.id) { ProjectRow(project: project) }
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { model.delete(project) }
                    }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") {
                            name = project.name
                            renaming = project
                        }
                        Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicate(project) }
                        Button("Delete", systemImage: "trash", role: .destructive) { model.delete(project) }
                    }
            }
            if model.unreadableCount > 0 {
                Label(
                    "^[\(model.unreadableCount) project](inflect: true) could not be read. The files were kept.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .overlay {
            if visibleProjects.isEmpty { ContentUnavailableView.search(text: search) }
        }
        .searchable(text: $search)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Sort", systemImage: "arrow.up.arrow.down") {
                    Picker("Sort", selection: $sortOrder) {
                        ForEach(SortOrder.allCases) { Text($0.title).tag($0) }
                    }
                }
            }
        }
    }

    private func startNaming() {
        name = ""
        isNaming = true
    }

    private func show(_ id: Project.ID?) { if let id { path = [id] } }
}

private struct ProjectRow: View {
    let project: Project

    var body: some View {
        HStack(spacing: 14) {
            PlanThumbnail(building: project.building).frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 3) {
                Text(project.name).font(.headline)
                if project.building.isEmpty {
                    Text("Not scanned yet").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text(
                        "^[\(project.building.roomCount) room](inflect: true), \(project.building.area.squareMetres)"
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                Text(project.modifiedAt, format: .dateTime.day().month().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension Double {
    /// Whole square metres are as precise as a phone scan deserves for a full home.
    var squareMetres: String {
        Measurement(value: self, unit: UnitArea.squareMeters)
            .formatted(
                .measurement(
                    width: .abbreviated, usage: .asProvided,
                    numberFormatStyle: .number.precision(.fractionLength(0))))
    }
}

extension Binding where Value == Bool {
    /// True while the optional has a value. Setting it to false clears the optional.
    init<Wrapped: Sendable>(presenting optional: Binding<Wrapped?>) {
        self.init(
            get: { optional.wrappedValue != nil },
            set: { if !$0 { optional.wrappedValue = nil } })
    }
}
