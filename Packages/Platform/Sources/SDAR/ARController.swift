import Foundation
import Observation
import SDCatalog
import SDCore
import SDDesign
import SDDiagnostics
import SDParametric
import SDPersistence
import SDRender
import SDSolve
import UIKit

#if !targetEnvironment(simulator)
    import ARKit
#endif

/// Shows one floor's design in the real home.
@MainActor
@Observable
public final class ARController {
    public static var isSupported: Bool {
        #if targetEnvironment(simulator)
            true
        #else
            ARWorldTrackingConfiguration.isSupported
        #endif
    }

    /// What keeps the phone from knowing where it is.
    public enum Trouble: Sendable { case starting, searchingMap, tooFast, tooDark, lost }

    /// What the screen shows of the tracker. It changes only when that looks different: redrawing
    /// twice a second makes an open menu hard to tap.
    public private(set) var guide: PlacementGuide
    @ObservationIgnored private var tracker: PlacementGuide {
        didSet { if !tracker.looksLike(guide) { guide = tracker } }
    }
    public private(set) var trouble: Trouble? = .starting
    /// The room the phone is in, once the home is placed.
    public private(set) var room: Room.ID?
    public private(set) var ruler = SpaceRuler()
    /// The real surface in the middle of the picture.
    public private(set) var target: SIMD3<Double>?
    /// Corners to point at, in order.
    public private(set) var corners: [PlanPoint] = []
    public private(set) var nextCorner: PlanPoint?
    public var isMeasuring = false { didSet { if !isMeasuring { clearRuler() } } }
    public var hidesBehindRealThings = true { didSet { updateHiding() } }
    /// The camera picture without RealityKit, for when that is black. Found out by itself, too.
    public var usesSimplePicture = false { didSet { driver.setSimplePicture(usesSimplePicture) } }
    /// How much of the picture, from the left, shows the home as it is. Nil for none.
    public var before: Double? { didSet { driver.setBefore(before) } }
    /// Finished walls and floors are where the real ones are. If those hid what is behind them, they
    /// would show through in patches. People still do.
    @ObservationIgnored var showsFinish = false {
        didSet { if showsFinish != oldValue { updateHiding() } }
    }
    /// Photos of this floor, newest first.
    public private(set) var photos: [SitePhoto] = []
    public private(set) var isTakingPhoto = false
    public private(set) var photoFailed = false
    @ObservationIgnored var showsPhotos = false {
        didSet { if showsPhotos != oldValue { showPhotos() } }
    }
    /// Keeps the home still while furniture is being moved.
    @ObservationIgnored public var isBusy = false

    @ObservationIgnored let driver: any ARDriver
    @ObservationIgnored let overlay: DesignOverlay
    @ObservationIgnored private let rulerOverlay = RulerOverlay()
    @ObservationIgnored private let store: ScanStore
    @ObservationIgnored private let photoStore: SitePhotoStore
    @ObservationIgnored private let floor: Floor
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private var searchingSince: Date?
    @ObservationIgnored private let outlines: [(Room.ID, [PlanPoint])]
    @ObservationIgnored private var usesMap = false

    /// How long to compare with a saved map before looking at the walls instead.
    private static let mapPatience = 12.0

    public init(floor: Floor, store: ScanStore, photos: SitePhotoStore) {
        self.floor = floor
        self.store = store
        photoStore = photos
        self.photos = photos.list().filter { $0.floor == floor.id }
        outlines = floor.rooms.map { ($0.id, floor.outline(of: $0, .centerline)) }
        #if targetEnvironment(simulator)
            driver = SimulatedARDriver(floor: floor)
        #else
            driver = DeviceARDriver()
        #endif
        overlay = DesignOverlay(hidesOtherRooms: driver.showsPhoto)
        guide = PlacementGuide(floor, saved: nil)
        tracker = PlacementGuide(floor, saved: nil)
        driver.add(overlay.root)
        driver.add(rulerOverlay.root)
    }

    public func start() {
        guard watch == nil else { return }
        let design = store.designMap(of: floor)
        var map: URL?
        if let design {
            map = store.designMapURL
            tracker = PlacementGuide(floor, saved: design.placement)
        } else if store.hasWorldMap {
            let placement = floor.placement(onScanMap: store.parts().compactMap(store.room))
            map = placement == nil ? nil : store.worldMapURL
            tracker = PlacementGuide(floor, saved: placement)
        }
        usesMap = map != nil
        driver.start(worldMap: map)
        updateHiding()
        watch = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self else { return }
                tick += 1
                if isMeasuring || tracker.phase == .pointing { aim() }
                if tick % 5 == 0 { look() }
            }
        }
    }

    private func updateHiding() {
        driver.setHidesBehindRealThings(hidesBehindRealThings && !showsFinish)
    }

    /// Remembers where the home is, so the next time is quicker.
    public func stop() {
        watch?.cancel()
        watch = nil
        var design: ScanStore.DesignMap?
        if tracker.phase == .placed, trouble == nil, let placement = tracker.placement,
            tracker.misfit ?? 1 < 0.06
        {
            design = .init(floor: floor, placement: placement)
        }
        driver.stop(saving: design, to: store)
    }

    // MARK: Looking

    private func look() {
        let reading = driver.reading()
        let trouble = reading.trouble
        if trouble != self.trouble { self.trouble = trouble }
        if reading.tracking == .searching {
            let since = searchingSince ?? .now
            searchingSince = since
            // ARKit would compare with the map forever. Walls can be found without it.
            if Date.now.timeIntervalSince(since) > Self.mapPatience { startWithoutMap() }
        } else {
            searchingSince = nil
        }
        guard let sight = reading.sight else { return }
        let wasPlaced = tracker.phase == .placed
        tracker.update(sight, isBusy: isBusy)
        overlay.put(tracker.placement, smoothly: wasPlaced && tracker.phase == .placed)
        if let plan = tracker.placement?.toPlan(sight.camera) {
            let now = outlines.first { PlanGeometry.contains($0.1, [plan.x, plan.z]) }?.0
            if now != room {
                room = now
                showPhotos()
            }
        }
    }

    public func startWithoutMap() {
        searchingSince = nil
        guard usesMap else { return }
        usesMap = false
        Log.info(.ar, "Saved map not recognized")
        driver.start(worldMap: nil)
        tracker.lookAgain()
        overlay.put(nil, smoothly: false)
    }

    public func lookAgain() {
        tracker.lookAgain()
        overlay.put(nil, smoothly: false)
    }

    public func confirm() { tracker.confirm() }

    public func tryAnother() {
        tracker.tryAnother()
        overlay.put(tracker.placement, smoothly: false)
    }

    // MARK: Pointing at corners

    public func startPointing(in room: Room.ID?) {
        // The map's position, if any, is no longer wanted.
        if trouble == .searchingMap { startWithoutMap() }
        tracker.startPointing()
        overlay.put(nil, smoothly: false)
        corners = tracker.corners(in: room ?? self.room)
        choose(corners.first)
    }

    public func choose(_ corner: PlanPoint?) {
        nextCorner = corner
        driver.expect(corner)
    }

    /// Takes the point in the middle of the picture for the corner asked for.
    public func markCorner() {
        guard let nextCorner, let point = target else { return }
        tracker.mark(nextCorner, at: point)
        overlay.put(tracker.placement, smoothly: false)
        let marked = tracker.marks.map(\.plan)
        choose(corners.first { corner in marked.allSatisfy { ($0 - corner).length > 0.01 } })
    }

    public func removeLastMark() {
        let last = tracker.marks.last?.plan
        tracker.removeLastMark()
        overlay.put(tracker.placement, smoothly: false)
        choose(last)
    }

    public func finishPointing() { tracker.finishPointing() }

    // MARK: Measuring

    private var middle: CGPoint { CGPoint(x: driver.view.bounds.midX, y: driver.view.bounds.midY) }

    private func aim() {
        guard let surface = driver.surface(at: middle) else {
            if target != nil { target = nil }
            return
        }
        let isPointing = tracker.phase == .pointing
        // A corner of a room counts at any height, so only walls matter.
        let around = isPointing ? surface.around.filter { abs($0.normal.y) < 0.2 } : surface.around
        let point = PointSnapper.snap(surface.point, to: around, reach: isPointing ? 0.12 : 0.04)
        // Every change draws the whole screen again, ten times a second.
        if target.map({ (($0 - point) * ($0 - point)).sum() > 1e-6 }) ?? true { target = point }
        if isMeasuring { rulerOverlay.show(from: ruler.start, to: ruler.end ?? target) }
    }

    public func setRulerPoint() {
        guard let target else { return }
        ruler.add(target)
        rulerOverlay.show(from: ruler.start, to: ruler.end)
    }

    public func clearRuler() {
        ruler.clear()
        target = nil
        rulerOverlay.show(from: nil, to: nil)
    }

    // MARK: Photos

    /// What was photographed in the room the phone is in.
    public var photosHere: [SitePhoto] { photos.filter { $0.room == room } }

    private func showPhotos() {
        // The pictures need memory, so they wait until someone wants to see them.
        if showsPhotos { overlay.photos.show(photosHere, on: floor, from: photoStore) }
    }

    /// Takes a picture and keeps it with the place it was taken from.
    public func takePhoto() async {
        guard !isTakingPhoto, trouble == nil, let placement = tracker.placement else { return }
        isTakingPhoto = true
        defer { isTakingPhoto = false }
        photoFailed = false
        guard let taken = await driver.takePhoto(on: floor.id) else {
            photoFailed = true
            return
        }
        var photo = taken.photo
        photo.room = room
        photo.eye = placement.toPlan(photo.eye)
        photo.right = placement.directionToPlan(photo.right)
        photo.up = placement.directionToPlan(photo.up)
        do {
            try photoStore.add(photo, picture: taken.picture)
            photos.insert(photo, at: 0)
            Log.info(.ar, "Photo of a wall saved, \(taken.picture.count / 1024) KB")
            showPhotos()
        } catch {
            Log.error(.ar, "Photo of a wall not saved: \(error)")
            photoFailed = true
        }
    }

    // MARK: Furniture

    /// The line of sight through a point of the picture, in the home's coordinates.
    func ray(at point: CGPoint) -> Ray? {
        guard let placement = tracker.placement else { return nil }
        return driver.ray(through: point)?.onPlan(placement)
    }

    /// The spot on the finished floor in the middle of the picture.
    public var aimedSpot: PlanPoint? {
        let ground = floor.rooms.first { $0.id == room }?.floorBuildUp ?? 0
        guard let ray = ray(at: middle), let spot = ray.meets(height: floor.elevation + ground),
            (spot - [ray.origin.x, ray.origin.z]).length < 6
        else { return nil }
        return spot
    }
}
