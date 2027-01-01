import Foundation
import SDCore
import SwiftUI

extension EnvironmentValues {
    /// How lengths and areas are shown.
    @Entry public var units = UnitSystem.metric
}

extension UnitSystem {
    public static let storageKey = "units"
    public static var systemDefault: UnitSystem {
        Locale.current.measurementSystem == .us ? .imperial : .metric
    }
}
