import SwiftUI
import UIKit

/// A drag with an exact number of fingers. SwiftUI's DragGesture can't tell them apart.
struct TouchPan: UIGestureRecognizerRepresentable {
    enum Phase {
        /// Where the finger first touched.
        case began(CGPoint)
        /// Where the finger is now, and its movement since the last call, in points.
        case moved(CGPoint, by: CGSize)
        case ended
        case cancelled
    }

    let touches: ClosedRange<Int>
    let onChange: (Phase) -> Void

    init(touches: ClosedRange<Int>, onChange: @escaping (Phase) -> Void) {
        self.touches = touches
        self.onChange = onChange
    }

    /// Only for movement, in points since the last call.
    init(touches: ClosedRange<Int>, onMove: @escaping (CGSize) -> Void) {
        self.init(touches: touches) { phase in
            if case .moved(_, let movement) = phase { onMove(movement) }
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> SimultaneousGestures { .init() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.minimumNumberOfTouches = touches.lowerBound
        recognizer.maximumNumberOfTouches = touches.upperBound
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let location = context.converter.localLocation
        let moved = recognizer.translation(in: recognizer.view)
        switch recognizer.state {
        case .began: onChange(.began(CGPoint(x: location.x - moved.x, y: location.y - moved.y)))
        case .changed:
            recognizer.setTranslation(.zero, in: recognizer.view)
            onChange(.moved(location, by: CGSize(width: moved.x, height: moved.y)))
        case .ended: onChange(.ended)
        case .cancelled, .failed: onChange(.cancelled)
        default: break
        }
    }
}

struct PinchZoom: UIGestureRecognizerRepresentable {
    /// Scale since the last call, and the point between the fingers.
    let onZoom: (Double, CGPoint) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> SimultaneousGestures { .init() }

    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        let recognizer = UIPinchGestureRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPinchGestureRecognizer, context: Context) {
        guard recognizer.state == .changed else { return }
        onZoom(recognizer.scale, context.converter.localLocation)
        recognizer.scale = 1
    }
}

/// Two fingers turning, in radians since they started. Clockwise is positive.
struct Twist: UIGestureRecognizerRepresentable {
    enum Phase {
        case began(CGPoint)
        case turned(Double)
        case ended
        case cancelled
    }

    let onChange: (Phase) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> SimultaneousGestures { .init() }

    func makeUIGestureRecognizer(context: Context) -> UIRotationGestureRecognizer {
        let recognizer = UIRotationGestureRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIRotationGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: onChange(.began(context.converter.localLocation))
        case .changed: onChange(.turned(recognizer.rotation))
        case .ended: onChange(.ended)
        case .cancelled, .failed: onChange(.cancelled)
        default: break
        }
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
