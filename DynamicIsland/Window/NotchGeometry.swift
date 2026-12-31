import AppKit

/// The notch, measured from the screen every time. Changing display scaling changes these numbers.
struct NotchGeometry {
    let size: CGSize
    /// Top center of the notch, in global screen coordinates.
    let topCenter: CGPoint

    /// Nil when no connected screen has a notch, for example with the lid closed.
    static func current() -> NotchGeometry? {
        for screen in NSScreen.screens {
            guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
                  screen.safeAreaInsets.top > 0, right.minX > left.maxX else { continue }
            return NotchGeometry(
                size: CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top),
                topCenter: CGPoint(x: (left.maxX + right.minX) / 2, y: screen.frame.maxY))
        }
        return nil
    }
}
