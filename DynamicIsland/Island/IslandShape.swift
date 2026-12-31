import SwiftUI

/// The island's silhouette: flush with the top edge, inverse curves at the top,
/// continuous-curvature corners at the bottom. Every dimension animates, so all
/// states are one shape that morphs.
nonisolated struct IslandShape: Shape {
    var outline: IslandOutline

    typealias Pair = AnimatablePair<CGFloat, CGFloat>

    var animatableData: AnimatablePair<Pair, AnimatablePair<Pair, Pair>> {
        get {
            .init(.init(outline.leading, outline.trailing),
                  .init(.init(outline.height, outline.bottomRadius), .init(outline.topLeading, outline.topTrailing)))
        }
        set {
            outline.leading = newValue.first.first
            outline.trailing = newValue.first.second
            outline.height = newValue.second.first.first
            outline.bottomRadius = newValue.second.first.second
            outline.topLeading = newValue.second.second.first
            outline.topTrailing = newValue.second.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let left = rect.midX - max(outline.leading, 0), right = rect.midX + max(outline.trailing, 0)
        let height = max(outline.height, 0)
        let top = rect.minY, bottom = rect.minY + height
        let leftFlare = min(max(outline.topLeading, 0), height / 2)
        let rightFlare = min(max(outline.topTrailing, 0), height / 2)
        // A continuous corner reaches further along each side than a circular one.
        let reach: CGFloat = 1.52866
        let r = min(max(outline.bottomRadius, 0), min(height - max(leftFlare, rightFlare), (right - left) / 2) / reach)

        var p = Path()
        p.move(to: CGPoint(x: left - leftFlare, y: top))
        p.addQuadCurve(to: CGPoint(x: left, y: top + leftFlare), control: CGPoint(x: left, y: top))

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

        p.addLine(to: CGPoint(x: right, y: top + rightFlare))
        p.addQuadCurve(to: CGPoint(x: right + rightFlare, y: top), control: CGPoint(x: right, y: top))
        p.closeSubpath()
        return p
    }
}

/// One droplet, or the liquid neck that joins it to whatever is on its left.
nonisolated struct BubbleShape: Shape {
    enum Part { case circle, neck }

    var bubbles: BubbleOutline
    let stripMiddle: CGFloat
    let index: Int
    let part: Part

    typealias Pair = AnimatablePair<CGFloat, CGFloat>

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<Pair, Pair>> {
        get {
            .init(bubbles.edge, .init(.init(bubbles.firstProgress, bubbles.secondProgress),
                                      .init(bubbles.firstSwell, bubbles.secondSwell)))
        }
        set {
            bubbles.edge = newValue.first
            bubbles.firstProgress = newValue.second.first.first
            bubbles.secondProgress = newValue.second.first.second
            bubbles.firstSwell = newValue.second.second.first
            bubbles.secondSwell = newValue.second.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX + bubbles.centerX(index), y: rect.minY + stripMiddle)
        let r = bubbles.radius(index)
        switch part {
        case .circle:
            return Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        case .neck:
            return neck(center: center, r: r, midX: rect.midX)
        }
    }

    private func neck(center: CGPoint, r: CGFloat, midX: CGFloat) -> Path {
        let sourceRadius = bubbles.radius(0)
        let source = midX + bubbles.centerX(0)
        let edge = index == 0 ? midX + bubbles.edge : source + sourceRadius
        // 0 when the droplet's middle crosses the edge, 1 when the neck snaps.
        let stretch = (center.x - edge) / (r + BubbleOutline.neckLimit)
        guard stretch > 0, stretch < 1 else { return Path() }

        // Both ends narrow to nothing at the snap, so the neck never disappears abruptly.
        // They stay wide until late, which fills the creases like liquid.
        let fullness = 1 - stretch * stretch
        let base = (index == 0 ? 1.15 * r : 0.97 * r) * fullness
        let angle = fullness * 88 * CGFloat.pi / 180
        let start = index == 0 ? edge : source + (sourceRadius * sourceRadius - base * base).squareRoot()
        let end = CGPoint(x: center.x - r * cos(angle), y: r * sin(angle))
        let waist = min(base, end.y) * (1 - 0.7 * stretch * stretch)
        let middle = (start + end.x) / 2
        // The island's side curves away near the bottom, so the neck must attach above that corner.
        let lowerBase = index == 0 ? min(base, 9) : base

        var p = Path()
        // Starts and ends slightly inside its neighbors, so no seam shows between the shapes.
        p.move(to: CGPoint(x: start - 2, y: center.y - base))
        p.addLine(to: CGPoint(x: start, y: center.y - base))
        p.addQuadCurve(to: CGPoint(x: end.x, y: center.y - end.y), control: CGPoint(x: middle, y: center.y - waist))
        p.addLine(to: CGPoint(x: center.x, y: center.y))
        p.addLine(to: CGPoint(x: end.x, y: center.y + end.y))
        p.addQuadCurve(to: CGPoint(x: start, y: center.y + lowerBase),
                       control: CGPoint(x: middle, y: center.y + min(waist, lowerBase)))
        p.addLine(to: CGPoint(x: start - 2, y: center.y + lowerBase))
        p.closeSubpath()
        return p
    }
}

/// The island, its droplets and the necks between them.
struct IslandSilhouette: View {
    let layout: IslandLayout

    var body: some View {
        ZStack {
            IslandShape(outline: layout.outline)
            ForEach(0..<2, id: \.self) { index in
                BubbleShape(bubbles: layout.bubbles, stripMiddle: layout.stripMiddle, index: index, part: .neck)
                BubbleShape(bubbles: layout.bubbles, stripMiddle: layout.stripMiddle, index: index, part: .circle)
            }
        }
    }
}
