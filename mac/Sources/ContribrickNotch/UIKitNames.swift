import AppKit

// The drawing files in `Shared` are written for UIKit. This gives them the few names they
// need on a Mac, so they stay the same files on both.

typealias UIColor = NSColor
typealias UIImage = NSImage
typealias UIBezierPath = NSBezierPath

extension NSColor {
    // AppKit's own white and black are grays, and asking a gray for its red raises an exception.
    static let white = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    static let black = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
}

enum UIAccessibility {
    static var isReduceMotionEnabled: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

final class UIGraphicsImageRendererFormat {
    var scale: CGFloat = 1
    var opaque = false
}

/// Draws with the origin at the top left, like UIKit.
struct UIGraphicsImageRenderer {
    struct Context { let cgContext: CGContext }

    let size: CGSize
    let format: UIGraphicsImageRendererFormat

    func image(_ draw: (Context) -> Void) -> NSImage {
        let width = max(1, Int((size.width * format.scale).rounded(.up)))
        let height = max(1, Int((size.height * format.scale).rounded(.up)))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return NSImage(size: size) }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: format.scale, y: -format.scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(Context(cgContext: context))
        NSGraphicsContext.restoreGraphicsState()
        guard let image = context.makeImage() else { return NSImage(size: size) }
        return NSImage(cgImage: image, size: size)
    }
}

extension NSBezierPath {
    convenience init(roundedRect rect: CGRect, cornerRadius: CGFloat) {
        self.init(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
    }

    convenience init(arcCenter: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {
        self.init()
        // AppKit counts in degrees, and its clockwise is the other way round in a flipped picture.
        appendArc(
            withCenter: arcCenter, radius: radius,
            startAngle: startAngle * 180 / .pi, endAngle: endAngle * 180 / .pi, clockwise: !clockwise
        )
    }

    func addLine(to point: CGPoint) { line(to: point) }

    func addCurve(to point: CGPoint, controlPoint1: CGPoint, controlPoint2: CGPoint) {
        curve(to: point, controlPoint1: controlPoint1, controlPoint2: controlPoint2)
    }

    func addQuadCurve(to point: CGPoint, controlPoint: CGPoint) {
        curve(to: point, controlPoint: controlPoint)
    }

    func apply(_ change: CGAffineTransform) {
        transform(using: AffineTransform(
            m11: change.a, m12: change.b, m21: change.c, m22: change.d, tX: change.tx, tY: change.ty
        ))
    }
}
