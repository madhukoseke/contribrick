import AppKit

/// Where the notch is on a screen, in screen coordinates.
enum NotchGeometry {
    /// Nil on a screen without a notch.
    static func notch(of screen: NSScreen) -> CGRect? {
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return nil }
        return notch(
            screen: screen.frame, leftWidth: left.width, rightWidth: right.width, height: screen.safeAreaInsets.top
        )
    }

    static func notch(screen: CGRect, leftWidth: CGFloat, rightWidth: CGFloat, height: CGFloat) -> CGRect? {
        let width = screen.width - leftWidth - rightWidth
        guard width > 0, height > 0 else { return nil }
        return CGRect(x: screen.minX + leftWidth, y: screen.maxY - height, width: width, height: height)
    }

    /// The open panel hangs from the top edge, centered on `centerX`. It gives up height, never
    /// its place on the screen, when the screen is short.
    static func panel(
        screen: CGRect, visibleBottom: CGFloat, centerX: CGFloat, topInset: CGFloat, wanted: CGSize
    ) -> CGRect {
        let height = min(wanted.height + topInset, screen.maxY - visibleBottom - 8)
        let x = min(max(centerX - wanted.width / 2, screen.minX), screen.maxX - wanted.width)
        return CGRect(x: x.rounded(), y: screen.maxY - height, width: wanted.width, height: height)
    }
}
