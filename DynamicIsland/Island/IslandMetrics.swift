import Foundation

/// Size and corner radii of the black shape. All values are points.
nonisolated struct IslandOutline: Equatable, Hashable, Sendable {
    var width: CGFloat
    var height: CGFloat
    /// Inverse curve where the shape meets the top of the screen.
    var topRadius: CGFloat
    var bottomRadius: CGFloat
}

/// Starting values chosen by eye. Apple does not publish radii, so tune them here.
nonisolated struct IslandMetrics: Equatable, Sendable {
    var notch: CGSize
    /// Added to the compact height, because the physical cutout can end slightly below the height macOS reports.
    /// Too tall still looks seamless; too short leaves the notch sticking out. Idle never uses this.
    var compactExtraHeight: CGFloat = Self.defaultCompactExtraHeight

    static let defaultCompactExtraHeight: CGFloat = 1

    static let compactSide: CGFloat = 56
    static let expandedWidth: CGFloat = 392
    /// The window never changes size; it only has to fit the largest shape plus spring overshoot.
    static let canvas = CGSize(width: 520, height: 220)

    var centerX: CGFloat { Self.canvas.width / 2 }

    func outline(for state: IslandState, swells: Bool = true) -> IslandOutline {
        switch state.presentation {
        case .idle:
            // Rounder than the hardware corner, so no black pixel can stick out past the notch.
            let swell: CGFloat = state.isHovering && swells ? 1 : 0
            return IslandOutline(width: notch.width + 8 * swell, height: notch.height + 3 * swell,
                                 topRadius: 4 * swell, bottomRadius: 13)
        case .compact:
            let swell: CGFloat = state.isHovering && swells ? 1 : 0
            return IslandOutline(width: notch.width + Self.compactSide * 2 + 8 * swell,
                                 height: notch.height + compactExtraHeight + 3 * swell,
                                 topRadius: 6, bottomRadius: 14)
        case .expanded:
            return IslandOutline(width: max(Self.expandedWidth, notch.width + 150),
                                 height: notch.height + (state.activity?.kind == .timer ? 74 : 120),
                                 topRadius: 10, bottomRadius: 34)
        }
    }
}
