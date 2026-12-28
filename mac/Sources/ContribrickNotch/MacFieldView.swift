import GameCore
import SpriteKit
import SwiftUI

/// Puts the field on screen and reads the mouse.
struct MacFieldView: NSViewRepresentable {
    let session: MacSession
    let layout: FieldLayout
    /// False while the panel is closed, so nothing is drawn or worked out.
    let isOpen: Bool

    func makeNSView(context: Context) -> MouseView {
        let view = MouseView()
        view.session = session
        view.layout = layout
        view.ignoresSiblingOrder = true
        view.preferredFramesPerSecond = 120
        let scene = FieldScene()
        scene.nextFrame = { [session, weak view] time in
            view?.steer()
            return session.frame(at: time)
        }
        scene.apply(layout, displayScale: context.environment.displayScale)
        view.presentScene(scene)
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        view.setAccessibilityLabel("Playfield. Move the mouse to steer, click to launch, press Space to pull.")
        return view
    }

    func updateNSView(_ view: MouseView, context: Context) {
        view.layout = layout
        (view.scene as? FieldScene)?.apply(layout, displayScale: context.environment.displayScale)
        view.isPaused = !isOpen
    }
}

/// The paddle goes where the pointer is, even when it slips off the side of the panel.
final class MouseView: SKView {
    weak var session: MacSession?
    var layout: FieldLayout?

    /// Read once per frame rather than on every mouse event, so the paddle never lags behind.
    func steer() {
        guard let window, let layout else { return }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        session?.steer(to: (point.x - layout.field.minX) / layout.scale)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { session?.click() }
}
