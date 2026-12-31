import SwiftUI

/// The island's silhouette: flush with the top edge, inverse curves at the top,
/// continuous-curvature corners at the bottom. Every dimension animates, so all
/// states are one shape that morphs.
nonisolated struct IslandShape: Shape {
    var outline: IslandOutline

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            .init(.init(outline.width, outline.height), .init(outline.topRadius, outline.bottomRadius))
        }
        set {
            outline.width = newValue.first.first
            outline.height = newValue.first.second
            outline.topRadius = newValue.second.first
            outline.bottomRadius = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let width = max(outline.width, 0), height = max(outline.height, 0)
        let left = rect.midX - width / 2, right = rect.midX + width / 2
        let top = rect.minY, bottom = rect.minY + height
        let flare = min(max(outline.topRadius, 0), height / 2)
        // A continuous corner reaches further along each side than a circular one.
        let reach: CGFloat = 1.52866
        let r = min(max(outline.bottomRadius, 0), min(height - flare, width / 2) / reach)

        var p = Path()
        p.move(to: CGPoint(x: left - flare, y: top))
        p.addQuadCurve(to: CGPoint(x: left, y: top + flare), control: CGPoint(x: left, y: top))

        func bottomLeft(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: left + x * r, y: bottom - y * r) }
        func bottomRight(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: right - x * r, y: bottom - y * r) }

        p.addLine(to: bottomLeft(0, reach))
        p.addCurve(to: bottomLeft(0.07491, 0.63149),
                   control1: bottomLeft(0, 1.08849), control2: bottomLeft(0, 0.86841))
        p.addCurve(to: bottomLeft(0.63149, 0.07491),
                   control1: bottomLeft(0.16906, 0.37282), control2: bottomLeft(0.37282, 0.16906))
        p.addCurve(to: bottomLeft(reach, 0),
                   control1: bottomLeft(0.86841, 0), control2: bottomLeft(1.08849, 0))

        p.addLine(to: bottomRight(reach, 0))
        p.addCurve(to: bottomRight(0.63149, 0.07491),
                   control1: bottomRight(1.08849, 0), control2: bottomRight(0.86841, 0))
        p.addCurve(to: bottomRight(0.07491, 0.63149),
                   control1: bottomRight(0.37282, 0.16906), control2: bottomRight(0.16906, 0.37282))
        p.addCurve(to: bottomRight(0, reach),
                   control1: bottomRight(0, 0.86841), control2: bottomRight(0, 1.08849))

        p.addLine(to: CGPoint(x: right, y: top + flare))
        p.addQuadCurve(to: CGPoint(x: right + flare, y: top), control: CGPoint(x: right, y: top))
        p.closeSubpath()
        return p
    }
}
