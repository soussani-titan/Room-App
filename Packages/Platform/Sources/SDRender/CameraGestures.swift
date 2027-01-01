import SwiftUI
import UIKit

/// A drag with an exact number of fingers. SwiftUI's DragGesture can't tell them apart.
struct TouchPan: UIGestureRecognizerRepresentable {
    let touches: ClosedRange<Int>
    /// Movement since the last call, in points.
    let onMove: (CGSize) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> SimultaneousGestures { .init() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.minimumNumberOfTouches = touches.lowerBound
        recognizer.maximumNumberOfTouches = touches.upperBound
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .changed else { return }
        let movement = recognizer.translation(in: recognizer.view)
        recognizer.setTranslation(.zero, in: recognizer.view)
        onMove(CGSize(width: movement.x, height: movement.y))
    }
}

struct PinchZoom: UIGestureRecognizerRepresentable {
    /// Scale since the last call.
    let onZoom: (Double) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> SimultaneousGestures { .init() }

    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        let recognizer = UIPinchGestureRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPinchGestureRecognizer, context: Context) {
        guard recognizer.state == .changed else { return }
        onZoom(recognizer.scale)
        recognizer.scale = 1
    }
}

/// Lets two fingers slide and zoom at once.
final class SimultaneousGestures: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer.view === other.view
    }
}
