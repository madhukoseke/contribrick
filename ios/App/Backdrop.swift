import GameCore
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The still parts of the picture, drawn once per screen size: the dark glass, the glowing
/// floor and the CRT look.
enum Backdrop {
    static func image(layout: FieldLayout, theme: Theme, displayScale: CGFloat) -> UIImage {
        let artist = SpriteArtist(density: displayScale)
        return artist.image(layout.size) { g in
            let field = layout.field
            let s = layout.scale
            Palette.glass.setFill()
            g.fill(CGRect(origin: .zero, size: layout.size))
            let middle = CGPoint(x: field.midX, y: field.minY + field.height * 0.36)
            artist.radial(g, [.hex(0x111a2c), .hex(0x0a0f1b), Palette.glass], [0, 0.55, 1],
                          center: middle, radius: layout.size.height * 0.62)
            let wall = CGPoint(x: field.midX, y: field.minY + (Rules.wallTop + 3.5 * Rules.pitch) * s)
            artist.radial(g, [theme.accent.withAlphaComponent(0.13), theme.accent.withAlphaComponent(0)], [0, 1],
                          center: wall, radius: field.width * 0.66)

            floor(g, layout: layout, theme: theme, artist: artist)
            frame(g, layout: layout, theme: theme, artist: artist)
        }
    }

    /// Lines running to a vanishing point fill the open space under the wall.
    private static func floor(_ g: CGContext, layout: FieldLayout, theme: Theme, artist: SpriteArtist) {
        let field = layout.field
        let horizon = field.minY + 640 * layout.scale
        let bottom = layout.size.height
        let area = CGRect(x: 0, y: horizon, width: layout.size.width, height: bottom - horizon)
        g.saveGState()
        g.clip(to: area)
        artist.gradient(g, [theme.accent.withAlphaComponent(0), theme.accent.withAlphaComponent(0.07)], [0, 1],
                        from: area.origin, to: CGPoint(x: area.minX, y: area.maxY))
        g.setLineWidth(1)
        let lines = CGMutablePath()
        let reach = Int((layout.size.width / (10 * layout.scale)).rounded(.up))
        for i in -reach...reach {
            lines.move(to: CGPoint(x: field.midX + CGFloat(i) * 5 * layout.scale, y: horizon))
            lines.addLine(to: CGPoint(x: field.midX + CGFloat(i) * 78 * layout.scale, y: bottom))
        }
        for i in 1...13 {
            let y = horizon + area.height * pow(CGFloat(i) / 13, 2.2)
            lines.move(to: CGPoint(x: area.minX, y: y))
            lines.addLine(to: CGPoint(x: area.maxX, y: y))
        }
        g.addPath(lines)
        g.replacePathWithStrokedPath()
        g.clip()
        artist.gradient(g, [theme.accent.withAlphaComponent(0), theme.accent.withAlphaComponent(0.24)], [0, 1],
                        from: area.origin, to: CGPoint(x: area.minX, y: area.maxY))
        g.restoreGState()
    }

    /// Side and top walls that fade out toward the paddle, so the open bottom reads as open.
    private static func frame(_ g: CGContext, layout: FieldLayout, theme: Theme, artist: SpriteArtist) {
        let field = layout.field
        let inset = (Rules.left - 3) * layout.scale
        let path = CGMutablePath()
        path.move(to: CGPoint(x: field.minX + inset, y: field.maxY))
        path.addLine(to: CGPoint(x: field.minX + inset, y: field.minY + inset))
        path.addLine(to: CGPoint(x: field.maxX - inset, y: field.minY + inset))
        path.addLine(to: CGPoint(x: field.maxX - inset, y: field.maxY))
        g.saveGState()
        g.addPath(path)
        g.setLineWidth(1.5)
        g.replacePathWithStrokedPath()
        g.clip()
        artist.gradient(g, [theme.accent.withAlphaComponent(0.55), theme.accent.withAlphaComponent(0.05)], [0, 1],
                        from: field.origin, to: CGPoint(x: field.minX, y: field.maxY))
        g.restoreGState()
    }

    /// Scanlines and darker corners, laid over everything.
    static func crt(size: CGSize, displayScale: CGFloat) -> UIImage {
        let artist = SpriteArtist(density: displayScale)
        return artist.image(size) { g in
            artist.radial(g, [.black.withAlphaComponent(0), .black.withAlphaComponent(0), .black.withAlphaComponent(0.42)],
                          [0, 0.62, 1], center: CGPoint(x: size.width / 2, y: size.height / 2),
                          radius: hypot(size.width, size.height) / 2)
            UIColor.black.withAlphaComponent(0.16).setFill()
            var y: CGFloat = 0
            while y < size.height {
                g.fill(CGRect(x: 0, y: y, width: size.width, height: 1))
                y += 3
            }
        }
    }
}
