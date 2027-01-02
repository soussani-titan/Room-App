import Foundation
import SDCatalog
import SDCore
import SDDesign
import SDPlan2D
import Testing

private let floor = DemoHome.apartment.makeProject().building.floors[0]

private func openings(_ kind: Opening.Kind, _ floor: Floor = floor) -> [(wall: Wall, opening: Opening)] {
    floor.walls.flatMap { wall in wall.openings.filter { $0.kind == kind }.map { (wall, $0) } }
}

private func isInside(_ wall: Wall) -> Bool {
    let beside = floor.roomsBeside(wall.id)
    return beside.positive != nil && beside.negative != nil
}

@Test func styleOfAllInsideDoorsLeavesTheFrontDoorAlone() throws {
    var changed = floor
    let inside = openings(.door).filter { isInside($0.wall) }
    let outside = openings(.door).filter { !isInside($0.wall) }
    try #require(inside.count > 1 && !outside.isEmpty)
    var style = inside[0].opening.standardStyle
    style.leaf = .glass
    style.motion = .sliding
    changed.setStyle(style, of: inside[0].opening.id, andOthers: true)
    #expect(changed.opening(inside[0].opening.id)?.style == style)
    for (_, door) in inside.dropFirst() {
        let now = try #require(changed.opening(door.id)).shownStyle
        #expect(now.leaf == .glass)
        #expect(now.motion == .hinged)
    }
    for (_, door) in outside { #expect(changed.opening(door.id) == door) }
    for (_, window) in openings(.window) { #expect(changed.opening(window.id) == window) }
}

@Test func windowsKeepTheirPartsWhenAllChange() throws {
    var changed = floor
    let windows = openings(.window).map(\.opening)
    var style = windows[0].standardStyle
    style.sashes = 4
    style.bars = .cross
    changed.setStyle(style, of: windows[0].id, andOthers: true)
    for window in windows.dropFirst() {
        let now = try #require(changed.opening(window.id)).shownStyle
        #expect(now.bars == .cross)
        #expect(now.sashes == window.standardStyle.sashes)
    }
}

@Test func usualStyleIsNotStored() {
    var changed = floor
    let window = openings(.window)[0].opening
    changed.setStyle(window.standardStyle, of: window.id)
    #expect(changed == floor)
}

@Test func anotherKindOfOpeningForgetsItsStyle() throws {
    var changed = floor
    let door = openings(.door)[0].opening
    var style = door.standardStyle
    style.leaf = .glass
    changed.setStyle(style, of: door.id)
    let didChange = changed.updateOpening(door.id) { $0.kind = .passage }
    #expect(didChange)
    #expect(changed.opening(door.id)?.style == nil)
}

@Test func styleSurvivesSaving() throws {
    var door = openings(.door)[0].opening
    door.style = door.standardStyle
    door.style?.motion = .double
    door.style?.casing = nil
    let copy = try JSONDecoder().decode(Opening.self, from: JSONEncoder().encode(door))
    #expect(copy == door)
}

@Test func plansShowHowDoorsMove() throws {
    let door = openings(.door)[0].opening
    func count(_ motion: Opening.Style.Motion) -> (arcs: Int, dashed: Int) {
        var changed = floor
        var style = door.standardStyle
        style.motion = motion
        changed.setStyle(style, of: door.id)
        let shapes = FloorPlan.drawing(of: changed, .init(scale: 50)).items.filter { $0.layer == .openings }
        return shapes.reduce(into: (0, 0)) { sum, item in
            switch item.shape {
            case .arc: sum.0 += 1
            case .polygon(_, _, let stroke?) where !stroke.dash.isEmpty: sum.1 += 1
            default: break
            }
        }
    }
    let (hinged, double, sliding) = (count(.hinged), count(.double), count(.sliding))
    #expect(double.arcs == hinged.arcs + 1)
    #expect(sliding.arcs == hinged.arcs - 1)
    #expect(sliding.dashed == hinged.dashed + 1)
}

@Test(arguments: Catalog.items.filter(\.hangsAtWindows).map(\.id))
func curtainsTakeTheSizeOfTheirWindow(_ id: String) throws {
    let item = try #require(Catalog.item(id))
    for (_, window) in openings(.window) {
        let spots = ItemSpots(floor, [])
        #expect(spots.dressings(at: window.id).isEmpty)
        let placed = try #require(spots.dressing(item, for: window.id))
        #expect(placed.size.x >= item.clamped([window.width, 1, 0.1]).x - 1e-6)
        #expect(floor.room(at: placed.position) != nil)
        #expect(placed.heights.upperBound >= window.sill + window.height - 1e-6)
        let hanging = ItemSpots(floor, [placed])
        for (_, other) in openings(.window) {
            #expect(hanging.dressings(at: other.id).map(\.id) == (other.id == window.id ? [placed.id] : []))
        }
    }
}

@Test func howFarDoorsReachIntoTheRoom() throws {
    let (_, door) = try #require(openings(.door).first { isInside($0.wall) })
    func depth(_ motion: Opening.Style.Motion) -> Double {
        var door = door
        door.style = door.standardStyle
        door.style?.motion = motion
        return door.swingDepth
    }
    #expect(door.swingDepth == door.width)
    #expect(depth(.double) == door.width / 2)
    #expect(depth(.sliding) == 0)
}
