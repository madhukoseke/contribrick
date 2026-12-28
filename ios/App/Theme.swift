import GameCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Colors for the wall, from a quiet day to the busiest. Matches `THEMES` in `js/00-core.js`.
struct Theme {
    let name: String
    /// Index 0 is a rest day, 1 to 4 are brick levels.
    let cells: [UIColor]
    let accent: UIColor

    static let phosphor = Theme(
        name: "Phosphor",
        cells: [.hex(0x131b21), .hex(0x12463a), .hex(0x11795a), .hex(0x22b57c), .hex(0x63f2a6)],
        accent: .hex(0x4deb9a)
    )
}

enum Palette {
    static let gold = UIColor.hex(0xffcf4a)
    static let rose = UIColor.hex(0xff5c8a)
    static let text = UIColor.hex(0xe6edf3)
    static let muted = UIColor.hex(0x8b98a5)
    /// Small text in the system font, which needs more contrast than the pixel font.
    static let soft = UIColor.hex(0xb3bdcb)
    static let card = UIColor.hex(0x0e121a)
    static let tile = UIColor.hex(0x1c2430)
    static let glass = UIColor.hex(0x070b14)
    static let pull = UIColor.hex(0x8fd8ff)
}

extension PowerUp {
    var color: UIColor {
        switch self {
        case .multiball: .hex(0x4de2ff)
        case .fireball: .hex(0xff7a29)
        case .widePaddle: .hex(0xa78bfa)
        case .extraLife: .hex(0xff5c8a)
        }
    }

    /// The developer joke shown first, and the plain name under it.
    var callout: (joke: String, name: String) {
        switch self {
        case .multiball: ("git fork!", "Multiball")
        case .fireball: ("hotfix!", "Fireball")
        case .widePaddle: ("pair programming!", "Wide paddle")
        case .extraLife: ("git revert!", "Extra ball")
        }
    }
}

extension RunSquare {
    var color: UIColor {
        switch self {
        case .quiet: .hex(0x232d38)
        case .bricks: Theme.phosphor.cells[3]
        case .lost: Palette.rose
        case .best: Palette.gold
        case .merged: .hex(0xa78bfa)
        }
    }
}

extension UIColor {
    static func hex(_ value: UInt32) -> UIColor {
        UIColor(
            red: CGFloat(value >> 16 & 0xff) / 255,
            green: CGFloat(value >> 8 & 0xff) / 255,
            blue: CGFloat(value & 0xff) / 255,
            alpha: 1
        )
    }

    func mixed(with other: UIColor, _ share: CGFloat) -> UIColor {
        var a = (r: CGFloat(0), g: CGFloat(0), b: CGFloat(0), a: CGFloat(0))
        var b = a
        getRed(&a.r, green: &a.g, blue: &a.b, alpha: &a.a)
        other.getRed(&b.r, green: &b.g, blue: &b.b, alpha: &b.a)
        return UIColor(
            red: a.r + (b.r - a.r) * share,
            green: a.g + (b.g - a.g) * share,
            blue: a.b + (b.b - a.b) * share,
            alpha: a.a + (b.a - a.a) * share
        )
    }

    func lighter(_ share: CGFloat) -> UIColor { mixed(with: .white, share) }
    func darker(_ share: CGFloat) -> UIColor { mixed(with: .black, share) }
}

/// The game's own pixel fonts. Sizes stay crisp at multiples of 8.
enum PixelFont {
    static let solid = "Contrib-Regular"
    static let dots = "ContribDots-Regular"
}

extension Font {
    static func pixel(_ size: CGFloat) -> Font { .custom(PixelFont.solid, fixedSize: size) }
    static func pixelDots(_ size: CGFloat) -> Font { .custom(PixelFont.dots, fixedSize: size) }
}
