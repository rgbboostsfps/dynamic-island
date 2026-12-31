import Foundation

/// The attached black shape. `leading` and `trailing` are measured from the middle of the notch,
/// so the island can grow on one side only.
nonisolated struct IslandOutline: Hashable, Sendable {
    var leading: CGFloat
    var trailing: CGFloat
    var height: CGFloat
    /// Inverse curves where the shape meets the top of the screen.
    var topLeading: CGFloat
    var topTrailing: CGFloat
    var bottomRadius: CGFloat

    var width: CGFloat { leading + trailing }
}

/// Detached droplets to the right of the island. Progress 0 is merged, 1 is fully separated.
nonisolated struct BubbleOutline: Hashable, Sendable {
    static let radius: CGFloat = 15
    static let gap: CGFloat = 7
    /// The liquid neck snaps once the gap grows past this.
    static let neckLimit: CGFloat = 5.5

    /// Right edge of the island, measured from the middle of the notch.
    var edge: CGFloat
    var firstProgress: CGFloat = 0
    var secondProgress: CGFloat = 0
    var firstSwell: CGFloat = 0
    var secondSwell: CGFloat = 0

    /// Distance of a bubble's middle from the middle of the notch.
    func centerX(_ index: Int) -> CGFloat {
        let merged = edge - Self.radius - 1
        let first = merged + firstProgress * (Self.gap + 2 * Self.radius + 1)
        return index == 0 ? first : first + secondProgress * (Self.gap + 2 * Self.radius)
    }

    func radius(_ index: Int) -> CGFloat { Self.radius + (index == 0 ? firstSwell : secondSwell) }
}

/// Everything the black shapes need, worked out from the state.
nonisolated struct IslandLayout: Hashable, Sendable {
    var outline: IslandOutline
    var bubbles: BubbleOutline
    /// Vertical middle of the strip beside the camera.
    var stripMiddle: CGFloat
}

/// Starting values chosen by eye. Apple does not publish radii, so tune them here.
nonisolated struct IslandMetrics: Equatable, Sendable {
    var notch: CGSize
    /// Added to the height beside the camera, because the physical cutout can end slightly below the height
    /// macOS reports. Matched by eye on the target Mac. Idle never uses this.
    var compactExtraHeight: CGFloat = Self.defaultCompactExtraHeight

    static let defaultCompactExtraHeight: CGFloat = 1
    static let compactSide: CGFloat = 56
    static let attachedSide: CGFloat = 40
    static let accessoryHeight: CGFloat = 32
    static let expandedWidth: CGFloat = 392
    /// The window never changes size; it only has to fit the largest shape plus spring overshoot.
    static let canvas = CGSize(width: 520, height: 260)

    var centerX: CGFloat { Self.canvas.width / 2 }

    func layout(for state: IslandState, swells: Bool = true) -> IslandLayout {
        let presentation = state.presentation
        let outline = outline(for: presentation, state: state, swells: swells && state.hover == .body)
        var bubbles = BubbleOutline(edge: outline.trailing)
        if case .minimal(_, let ids) = presentation {
            bubbles.firstProgress = 1
            bubbles.secondProgress = ids.count > 1 ? 1 : 0
            if swells, case .bubble(let id) = state.hover {
                bubbles.firstSwell = ids.first == id ? 1.5 : 0
                bubbles.secondSwell = ids.dropFirst().first == id ? 1.5 : 0
            }
        }
        return IslandLayout(outline: outline, bubbles: bubbles, stripMiddle: notch.height / 2)
    }

    private func outline(for presentation: IslandState.Presentation, state: IslandState, swells: Bool) -> IslandOutline {
        let swell: CGFloat = swells ? 1 : 0
        let half = notch.width / 2
        let strip = notch.height + compactExtraHeight + 3 * swell

        func symmetric(side: CGFloat) -> IslandOutline {
            IslandOutline(leading: half + side + 4 * swell, trailing: half + side + 4 * swell, height: strip,
                          topLeading: 6, topTrailing: 6, bottomRadius: 14)
        }
        func large(content: CGFloat, accessory: IslandAlert?) -> IslandOutline {
            let side = max(Self.expandedWidth / 2, half + 75)
            return IslandOutline(leading: side, trailing: side,
                                 height: notch.height + content + (accessory == nil ? 0 : Self.accessoryHeight),
                                 topLeading: 10, topTrailing: 10, bottomRadius: 34)
        }

        switch presentation {
        case .idle:
            // Rounder than the hardware corner, so no black pixel can stick out past the notch.
            return IslandOutline(leading: half + 4 * swell, trailing: half + 4 * swell, height: notch.height + 3 * swell,
                                 topLeading: 4 * swell, topTrailing: 4 * swell, bottomRadius: 13)
        case .compact:
            return symmetric(side: Self.compactSide)
        case .minimal:
            // Grows on the left only; the bubbles sit right beside the notch on the right.
            return IslandOutline(leading: half + Self.attachedSide + 4 * swell, trailing: half, height: strip,
                                 topLeading: 6, topTrailing: 0, bottomRadius: 14)
        case .expanded(let id, let accessory):
            if case .timer? = state.activity(id)?.content { return large(content: 74, accessory: accessory) }
            return large(content: 120, accessory: accessory)
        case .timerPicker(let accessory):
            return large(content: 104, accessory: accessory)
        case .alert(let alert, let accessory):
            switch alert.slot {
            case .timerFinished: return large(content: 70, accessory: accessory)
            case .level: return symmetric(side: 82)
            case .headphones: return symmetric(side: 72)
            case .lowBattery, .charging: return symmetric(side: 60)
            }
        }
    }

    /// What is under a point in the canvas, or nil outside the black shapes.
    func target(at point: CGPoint, layout: IslandLayout, state: IslandState) -> IslandState.HoverTarget? {
        let canvas = CGRect(origin: .zero, size: Self.canvas)
        if IslandShape(outline: layout.outline).path(in: canvas).contains(point) { return .body }
        guard case .minimal(_, let ids) = state.presentation else { return nil }
        for (index, id) in ids.prefix(2).enumerated() {
            let dx = point.x - (centerX + layout.bubbles.centerX(index)), dy = point.y - layout.stripMiddle
            if hypot(dx, dy) <= layout.bubbles.radius(index) { return .bubble(id) }
        }
        return nil
    }
}
