import Foundation
import Observation
import SDCatalog
import SDCore
import SDDesign
import SDDiagnostics
import SDPersistence
import SDScan
import SDSolve

/// One open project. Each edit is on disk before this returns; the full file follows
/// once editing pauses.
@MainActor
@Observable
final class ProjectSession {
    private(set) var project: Project
    private(set) var saveFailed = false
    /// Goes up with every change.
    private(set) var revision = 0
    /// Something the user should know about the last edit. Shown for a moment.
    var notice: Notice?

    private var undoStack: [Project.Content] = []
    private var redoStack: [Project.Content] = []

    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    private static let undoLimit = 200

    struct Notice: Equatable {
        let id = UUID()
        let text: String
        var isWarning = false
    }

    init(project: Project, store: ProjectStore) {
        self.project = project
        self.store = store
        readScanQuality()
    }

    var scan: ScanStore { store.scan(of: project.id) }
    var photos: SitePhotoStore { store.photos(of: project.id) }

    func updatePhoto(_ photo: SitePhoto) {
        do { try photos.update(photo) } catch { report(error, "This note could not be saved.") }
    }

    func deletePhoto(_ id: SitePhoto.ID) -> Bool {
        do { try photos.delete(id) } catch {
            report(error, "This photo could not be deleted.")
            return false
        }
        return true
    }

    private func report(_ error: any Error, _ text: String) {
        Log.error(.storage, "\(text) \(error)")
        notice = .init(text: text, isWarning: true)
    }

    /// Takes over a scanned home. The scan counts as finished only once the home is saved.
    /// - Parameter addsFurniture: false leaves out what the scan found, apart from rooms.
    func finishScan(with scanned: ScannedHome, _ built: ScanStore.Built, addsFurniture: Bool) {
        let wasEmpty = project.building.isEmpty
        if !wasEmpty { saveVersion(.beforeScan) }
        let old = project.building
        change {
            if !scanned.replaced.isEmpty { record(.changeItems([], removed: scanned.replaced)) }
            record(.replaceBuilding(scanned.assembly.building))
            if let follow = project.furnitureFollowing(old) { record(follow) }
            project.surfacesFollowing(old).forEach(record)
            if addsFurniture, !scanned.furniture.isEmpty {
                record(.changeItems(scanned.furniture, removed: []))
            }
        }
        if wasEmpty { undoStack = [] }  // Undoing a first scan would only hide the home.
        save()
        guard !saveFailed else { return }
        do {
            // As they are now: pieces move along with their walls.
            let scannedItems = Set(scanned.scannedItems.map(\.id))
            var built = built
            built.items = project.items.filter { scannedItems.contains($0.id) }
            try scan.markFinished(built)
        } catch {
            Log.error(.storage, "Scan not marked as finished: \(error)")
        }
        readScanQuality()
    }

    /// How good the scan of each room is. Rooms drawn by hand have none.
    private(set) var scanQuality: [Room.ID: ScanQuality] = [:]

    private func readScanQuality() {
        let scan = scan
        let parts = scan.parts()
        let scanned = Set(parts.map(\.room))
        scanQuality = parts.reduce(into: [:]) { result, part in
            let open = floor(with: part.room)?.openLength(of: part.room, to: scanned) ?? 0
            result[part.room] = scan.room(part).map {
                ScanQuality($0, goodTracking: part.goodTracking, open: open)
            }
        }
    }

    // MARK: Versions

    var versions: VersionStore { store.versions(of: project.id) }

    @discardableResult
    func saveVersion(_ origin: VersionStore.Version.Origin, label: String? = nil) -> Bool {
        do {
            try versions.save(project, origin: origin, label: label)
            return true
        } catch {
            Log.error(.storage, "Version not saved: \(error)")
            return false
        }
    }

    /// Brings an earlier home back. Undo takes it away again.
    func restore(_ version: VersionStore.Version) -> Bool {
        do {
            let old = try versions.load(version.id)
            saveVersion(.beforeRestore)
            apply(project.edits(reaching: old.content))
            return true
        } catch {
            Log.error(.storage, "Version not restored: \(error)")
            return false
        }
    }

    // MARK: Editing

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// Makes one change. Furniture and coverings stay with their walls.
    func apply(_ edit: Edit) {
        let old = project.building
        change {
            record(edit)
            guard project.building != old else { return }
            if let follow = project.furnitureFollowing(old) { record(follow) }
            project.surfacesFollowing(old).forEach(record)
        }
    }

    /// Makes several changes that are undone together.
    func apply(_ edits: [Edit]) { change { edits.forEach(record) } }

    private func change(_ make: () -> Void) {
        let (before, old) = (project.content, project)
        make()
        if let follow = project.lampsFollowing(old) { record(follow) }
        guard project.content != before else { return }
        undoStack.append(before)
        if undoStack.count > Self.undoLimit { undoStack.removeFirst() }
        redoStack = []
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(project.content)
        project.edits(reaching: previous).forEach(record)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project.content)
        project.edits(reaching: next).forEach(record)
    }

    func floor(_ id: Floor.ID) -> Floor? { project.building.floors.first { $0.id == id } }

    func floor(with room: Room.ID) -> Floor? {
        project.building.floors.first { $0.rooms.contains { $0.id == room } }
    }

    /// Saves a changed floor, and says so when the change made a tape measure useless.
    func commit(_ floor: Floor) {
        let lost = (self.floor(floor.id)?.measurements.count ?? 0) - floor.measurements.count
        apply(.replaceFloor(floor))
        if lost > 0 {
            notice = .init(
                text: lost == 1
                    ? "One tape measure no longer fits and was removed. Undo brings it back."
                    : "\(lost) tape measures no longer fit and were removed. Undo brings them back.")
        }
    }

    /// Changes more than one floor, or which floors there are.
    func editHome(_ change: (inout Building) -> Void) {
        var building = project.building
        change(&building)
        apply(.replaceBuilding(building))
    }

    /// Changes a floor. Shows `failure` when the change isn't possible.
    func edit(_ id: Floor.ID, orSay failure: String, _ change: (inout Floor) -> Bool) {
        guard var floor = floor(id) else { return }
        if change(&floor) {
            commit(floor)
        } else {
            notice = .init(text: failure, isWarning: true)
        }
    }

    /// Deletes a room and the furniture in it.
    func deleteRoom(_ id: Room.ID, on floorID: Floor.ID) {
        guard var floor = floor(floorID), let room = floor.rooms.first(where: { $0.id == id }) else { return }
        let outline = floor.outline(of: room, .centerline)
        guard floor.deleteRoom(id) else {
            notice = .init(text: "This room can't be deleted.", isWarning: true)
            return
        }
        let furniture = project.deletingItems {
            $0.floor == floorID && PlanGeometry.contains(outline, $0.position)
        }
        apply([.replaceFloor(floor)] + (furniture.map { [$0] } ?? []))
    }

    /// Shows another design. Nothing of the home changes, so this is no step for undo. Undo shows the
    /// design again in which it changes something.
    func show(_ design: Design.ID) {
        guard design != project.activeDesign, project.design(design) != nil else { return }
        record(.showDesign(design))
    }

    // MARK: Furniture

    func items(_ ids: Set<PlacedItem.ID>) -> [PlacedItem] { project.items.filter { ids.contains($0.id) } }

    /// Stairs of a design, and the openings they need. Nil for the design that is shown.
    func wells(_ design: Design.ID? = nil) -> [StairWell] {
        StairWell.all(
            in: project.building, design.flatMap { project.design($0) }?.items ?? project.items)
    }

    func change(_ items: [PlacedItem]) { apply(.changeItems(items, removed: [])) }

    func delete(_ items: [PlacedItem]) {
        let locked = items.count { $0.isLocked }
        if locked > 0 { notice = .init(text: "Locked furniture isn't deleted. Unlock it first.") }
        apply(.changeItems([], removed: items.filter { !$0.isLocked }.map(\.id)))
    }

    /// Adds an item at a good free spot.
    func add(_ item: CatalogItem, in room: Room.ID?, on floorID: Floor.ID) -> PlacedItem? {
        guard let floor = floor(floorID) else { return nil }
        let spots = ItemSpots(floor, project.items, wells: wells())
        guard let room = floor.rooms.first(where: { $0.id == room }) ?? spots.room(for: item) else {
            return nil
        }
        let fitted = BuiltIn(catalogID: item.id).flatMap {
            BuiltInDraft($0, floor, room, among: project.items.filter { $0.floor == floorID })?.item
        }
        let heating = item.connection == .floorHeating ? FloorHeating.fitted(item, in: room, of: floor) : nil
        let placed = fitted ?? heating ?? spots.place(item, in: room)
        apply(.changeItems([placed], removed: []))
        return placed
    }

    /// Adds an item where the user looks, or close by where it belongs.
    func add(_ item: CatalogItem, at spot: PlanPoint?, in room: Room.ID?, on floorID: Floor.ID) -> PlacedItem?
    {
        guard let spot, item.mount == .floor, BuiltIn(catalogID: item.id) == nil, let floor = floor(floorID),
            floor.room(at: spot) != nil
        else {
            return add(item, in: room, on: floorID)
        }
        let snapper = ItemSnapper(Surroundings(floor, project.items))
        let placed = snapper.snap(
            item.placed(on: floorID, at: spot), hugsWalls: item.prefersWall,
            reach: item.prefersWall ? 0.6 : 0.15
        ).item
        apply(.changeItems([placed], removed: []))
        return placed
    }

    // MARK: Tape measures

    func measure(_ target: TapeMeasure.Target, _ distance: Double, on id: Floor.ID, units: UnitSystem) {
        guard var floor = floor(id) else { return }
        let measurement = TapeMeasure(target: target, distance: distance)
        floor.record(measurement)
        let result = Calibrator().fit(floor)
        apply(.replaceFloor(result.floor))
        guard let fit = result.fits.first(where: { $0.id == measurement.id }) else { return }
        if result.largestMisfit > Calibrator.conflict {
            notice = .init(
                text: "Your tape measures don't agree. Open Tape Measures to see which one is off.",
                isWarning: true)
        } else {
            let off = abs(fit.measured - fit.scanned)
            notice = .init(
                text: off < 0.005
                    ? "The plan was right here."
                    : "Corrected. The plan was off by \(units.smallLength(off)) here.")
        }
    }

    func removeMeasurement(_ id: TapeMeasure.ID, on floorID: Floor.ID) {
        guard var floor = floor(floorID) else { return }
        floor.measurements.removeAll { $0.id == id }
        apply(.replaceFloor(Calibrator().fit(floor).floor))
    }

    // MARK: Saving

    private func record(_ edit: Edit) {
        project.apply(edit, at: .now)
        revision += 1
        do {
            try store.append(edit, to: project)
        } catch {
            Log.error(.storage, "Journal write failed: \(error)")
            save()  // The full save doesn't depend on the journal.
            return
        }
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Saves now if anything is waiting. Call when leaving the project or the app.
    func flush() {
        if pendingSave != nil { save() }
    }

    private func save() {
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try store.save(project)
            saveFailed = false
        } catch {
            saveFailed = true
            Log.error(.storage, "Save failed: \(error)")
        }
    }
}
