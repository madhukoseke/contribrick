import SpriteKit
import SwiftUI

/// Puts the field on screen and reads the thumb.
struct FieldView: UIViewRepresentable {
    let session: GameSession
    let layout: FieldLayout

    func makeUIView(context: Context) -> ThumbView {
        let view = ThumbView()
        view.session = session
        view.configure()
        let scene = FieldScene()
        scene.nextFrame = { [session] in session.frame(at: $0) }
        scene.apply(layout, displayScale: context.environment.displayScale)
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ view: ThumbView, context: Context) {
        view.unitsPerPoint = 1 / layout.scale
        (view.scene as? FieldScene)?.apply(layout, displayScale: context.environment.displayScale)
    }
}

/// Slide anywhere to move the paddle by the same amount. Flick down, or tap with a second
/// finger, to pull. Touches land on the whole screen, so the thumb never has to cover the ball.
final class ThumbView: SKView {
    weak var session: GameSession?
    var unitsPerPoint: CGFloat = 1

    private var thumb: UITouch?
    /// When each other finger came down.
    private var otherTouches: [ObjectIdentifier: TimeInterval] = [:]
    private var last = CGPoint.zero
    private var recent: [(time: TimeInterval, point: CGPoint)] = []
    private var lastPull: TimeInterval = 0

    private static let flickWindow = 0.1
    private static let flickDistance: CGFloat = 32

    func configure() {
        isMultipleTouchEnabled = true
        ignoresSiblingOrder = true
        preferredFramesPerSecond = 120
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction
        accessibilityLabel = "Playfield"
        accessibilityHint = "Slide to move the paddle. Lift to launch. Flick down to pull the ball."
        #if DEBUG
        let shows = ProcessInfo.processInfo.arguments.contains("-stats")
        showsFPS = shows
        showsNodeCount = shows
        showsDrawCount = shows
        #endif
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if thumb == nil || session?.stage == .paused {
                follow(touch)
            } else {
                otherTouches[ObjectIdentifier(touch)] = touch.timestamp
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let thumb, touches.contains(thumb) else { return }
        let point = thumb.location(in: self)
        session?.thumbMoved((point.x - last.x) * unitsPerPoint)
        last = point
        noticeFlick(at: point, time: thumb.timestamp)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            // Only a quick tap pulls, so putting down a new thumb to swap hands doesn't.
            if let start = otherTouches.removeValue(forKey: ObjectIdentifier(touch)), touch.timestamp - start < 0.25 {
                session?.pull()
            }
        }
        lift(touches, event, cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { otherTouches[ObjectIdentifier(touch)] = nil }
        lift(touches, event, cancelled: true)
    }

    private func follow(_ touch: UITouch) {
        otherTouches[ObjectIdentifier(touch)] = nil
        thumb = touch
        last = touch.location(in: self)
        recent = [(touch.timestamp, last)]
        session?.thumbDown()
    }

    private func lift(_ touches: Set<UITouch>, _ event: UIEvent?, cancelled: Bool) {
        guard let thumb, touches.contains(thumb) else { return }
        self.thumb = nil
        // Another finger still on the glass takes over the steering.
        let next = event?.touches(for: self)?.first {
            !touches.contains($0) && $0.phase != .ended && $0.phase != .cancelled
        }
        if let next { follow(next) } else { session?.thumbUp(cancelled: cancelled) }
    }

    private func noticeFlick(at point: CGPoint, time: TimeInterval) {
        recent.append((time, point))
        recent.removeAll { time - $0.time > Self.flickWindow }
        guard let first = recent.first, time - lastPull > 0.35 else { return }
        let down = point.y - first.point.y
        guard down > Self.flickDistance, down > 1.3 * abs(point.x - first.point.x) else { return }
        lastPull = time
        recent.removeAll()
        session?.pull()
    }
}
