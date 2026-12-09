import Foundation
import SwiftUI

enum AppPage: String, CaseIterable, Identifiable {
    case observe
    case dates
    case share

    var id: String { rawValue }

    var title: String {
        switch self {
        case .observe: return "观月"
        case .dates: return "日子"
        case .share: return "分享"
        }
    }

    var symbol: String {
        switch self {
        case .observe: return "moon.stars"
        case .dates: return "calendar"
        case .share: return "square.and.arrow.up"
        }
    }

    /// A resting shift of 108° per civil day, the same as the web sky.
    static let skyPosePerDay = 108.0 * Double.pi / 180.0

    /// Put the default view on a rich part of the sky instead of the empty
    /// galactic poles that 108°/day happens to land on for common dates.
    static let skyPoseOffset = 264.0 * Double.pi / 180.0

    func bottomFraction(wide: Bool) -> CGFloat {
        switch self {
        case .observe:
            return wide ? 0.23 : 0.29
        case .dates:
            return wide ? 0.37 : 0.46
        case .share:
            return wide ? 0.47 : 0.50
        }
    }
}

enum MoonMode: String, CaseIterable, Identifiable {
    case single
    case dual

    var id: String { rawValue }
    var title: String { self == .single ? "单月" : "双月" }
}
