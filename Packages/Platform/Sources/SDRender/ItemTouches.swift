import SDCore
import SDDesign
import SDParametric
import SwiftUI

/// Turns fingers on a 3D picture into moving and turning furniture. Shared by 3D and AR.
@MainActor
package struct ItemTouches {
    /// Height of the touched point while an item follows the finger.
    private var grabHeight: Double?
    package private(set) var isTurning = false

    /// What the touch was for, when it wasn't for furniture or has ended.
    package enum Outcome {
        /// Nothing was under the finger. It moved this far.
        case elsewhere(CGSize)
        case changed([PlacedItem])
    }

    /// How far furniture jumps to walls and other furniture, in metres.
    private static let reach = 0.12

    package init() {}

    package var isBusy: Bool { isTurning || grabHeight != nil }

    /// - Parameter ray: the line of sight through a point, in the home's coordinates.
    package mutating func drag(
        _ phase: TouchPan.Phase, _ editor: inout ItemEditor, in floors: [Floor], _ items: [PlacedItem],
        ray: (CGPoint) -> Ray?, hit: (Ray) -> (place: ItemPlace, point: SIMD3<Double>)?
    ) -> Outcome? {
        switch phase {
        case .began(let point):
            grabHeight = nil
            guard !isTurning, let hit = ray(point).flatMap(hit),
                let floor = floors.first(where: { $0.id == hit.place.item.floor })
            else { return nil }
            if editor.beginMove(hit.place.id, at: [hit.point.x, hit.point.z], in: floor, items) {
                grabHeight = hit.point.y
            }
        case .moved(let point, let movement):
            guard let grabHeight else { return .elsewhere(movement) }
            if let place = ray(point)?.meets(height: grabHeight) {
                editor.move(to: place, reach: Self.reach)
            }
        case .ended:
            defer { grabHeight = nil }
            if grabHeight != nil { return .changed(editor.end()) }
        case .cancelled:
            if grabHeight != nil { editor.cancel() }
            grabHeight = nil
        }
        return nil
    }

    package mutating func turn(
        _ phase: Twist.Phase, _ editor: inout ItemEditor, in floors: [Floor], _ items: [PlacedItem]
    ) -> Outcome? {
        switch phase {
        case .began:
            guard let item = items.first(where: { editor.selection.contains($0.id) }),
                let floor = floors.first(where: { $0.id == item.floor })
            else { return nil }
            isTurning = editor.beginTurn(towards: 0, in: floor, items)
            if isTurning { grabHeight = nil }
        case .turned(let angle): if isTurning { editor.turn(towards: angle, isFree: true) }
        case .ended:
            defer { isTurning = false }
            if isTurning { return .changed(editor.end()) }
        case .cancelled:
            if isTurning { editor.cancel() }
            isTurning = false
        }
        return nil
    }
}
