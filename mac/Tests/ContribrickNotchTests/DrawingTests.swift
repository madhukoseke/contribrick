import AppKit
import GameCore
import SpriteKit
import SwiftUI
import Testing
@testable import ContribrickNotch

struct DrawingTests {
    @Test func colorsMixLikeOnTheIPhone() {
        #expect(UIColor.hex(0x000000).lighter(1) == UIColor.hex(0xffffff))
        #expect(UIColor.hex(0xffffff).darker(1) == UIColor.hex(0x000000))
    }

    /// Drawing every sprite and the backdrop once is enough to find a call that AppKit rejects.
    @Test func everySpriteDrawsAtFullSharpness() {
        let sprites = Sprites(theme: .phosphor, density: 2)
        let layout = FieldLayout(size: CGSize(width: 360, height: 752), safeArea: EdgeInsets())
        let backdrop = Backdrop.image(layout: layout, theme: .phosphor, displayScale: 2)
        #expect(SKTexture(image: backdrop).cgImage().width == 720)
        #expect(sprites.ball.cgImage().width > Int(Sprites.ballSize.width))
    }

    @Test func picturesStartAtTheTopLeft() throws {
        let format = UIGraphicsImageRendererFormat()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2), format: format).image {
            $0.cgContext.setFillColor(UIColor.hex(0xffffff).cgColor)
            $0.cgContext.fill(CGRect(x: 0, y: 0, width: 2, height: 1))
        }
        let pixels = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil)?.dataProvider?.data as Data?)
        #expect(pixels.first == 255 && pixels.last == 0)
    }
}
