import Foundation
import CoreGraphics

enum EdgeSide: String, CaseIterable, Codable, Identifiable {
    case left
    case right

    var id: String { rawValue }

    var label: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        }
    }

    var descriptionText: String {
        switch self {
        case .left: return "Linked Mac on the left"
        case .right: return "Linked Mac on the right"
        }
    }
}

enum RemoteAnchor: String, CaseIterable, Codable, Identifiable {
    case top
    case center
    case bottom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .top: return "Top"
        case .center: return "Center"
        case .bottom: return "Bottom"
        }
    }

    /// Normalized vertical offset on the remote display (0 = top, 0.5 = center, 1 = bottom).
    var normalizedOffset: CGFloat {
        switch self {
        case .top: return 0.0
        case .center: return 0.5
        case .bottom: return 1.0
        }
    }
}

struct AlignmentTarget: Equatable, Codable {
    var side: EdgeSide
    var anchor: RemoteAnchor
    /// Top-down normalized position [0.0, 1.0] on the local display (0 = top edge, 1 = bottom edge).
    var localFraction: CGFloat
}

struct AlignmentOutcome: Equatable {
    let localName: String
    let remoteName: String
    let previousTarget: AlignmentTarget
    let achievedFraction: CGFloat
    let requestedTarget: AlignmentTarget
}
