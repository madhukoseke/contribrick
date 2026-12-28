import AppKit
import Observation
import SwiftUI

@Observable
final class PanelState {
    var isOpen = false
    /// The height of the notch or the menu bar, which the panel starts behind.
    var topInset: CGFloat = 0
}

/// Owns the two windows: a small one over the notch that waits for a click, and the panel.
final class NotchController: NSObject, NSWindowDelegate {
    /// The field at half size, with the score above and the keys below. See `FieldLayout`.
    private static let panelSize = CGSize(
        width: 360, height: 600 + FieldLayout.hudHeight + FieldLayout.thumbZone
    )

    private let session: MacSession
    private let state = PanelState()
    private var button: NSPanel?
    private var panel: GamePanel?
    private var closedAt = -Double.infinity

    init(session: MacSession) {
        self.session = session
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        // Switching apps with the keyboard also puts the game away.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(otherAppActivated),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        placeButton()
    }

    // MARK: The notch

    @objc private func screensChanged() {
        close()
        placeButton()
    }

    private func placeButton() {
        button?.orderOut(nil)
        button = nil
        guard let screen = NSScreen.screens.first(where: { NotchGeometry.notch(of: $0) != nil }),
              let notch = NotchGeometry.notch(of: screen) else { return }
        // Room to grow a little when the pointer is on it.
        let frame = CGRect(x: notch.minX - 8, y: notch.minY - 6, width: notch.width + 16, height: notch.height + 6)
        let button = NotchPanel(frame: frame)
        button.contentView = FirstClickHostingView(rootView: NotchButton(notch: notch.size) { [weak self] in
            self?.open(on: screen)
        })
        button.orderFrontRegardless()
        self.button = button
    }

    // MARK: Opening and closing

    /// From the menu bar icon. Clicking the icon first takes the keyboard away from the panel, which
    /// closes it, so a panel that closed a moment ago was closed by this same click.
    func toggle(on screen: NSScreen?) {
        if state.isOpen {
            close()
        } else if ProcessInfo.processInfo.systemUptime - closedAt > 0.4 {
            open(on: screen)
        }
    }

    func open(on screen: NSScreen? = nil) {
        guard !state.isOpen, let screen = screen ?? button?.screen ?? NSScreen.main else { return }
        let notch = NotchGeometry.notch(of: screen)
        let topInset = notch?.height ?? max(24, screen.frame.maxY - screen.visibleFrame.maxY)
        let frame = NotchGeometry.panel(
            screen: screen.frame, visibleBottom: screen.visibleFrame.minY,
            centerX: notch?.midX ?? screen.frame.midX, topInset: topInset, wanted: Self.panelSize
        )
        let panel = panel ?? makePanel()
        self.panel = panel
        session.opened()
        state.topInset = topInset
        state.isOpen = true
        panel.setFrame(frame, display: true)
        panel.makeKeyAndOrderFront(nil)
        panel.reveal(from: notch?.size ?? CGSize(width: 180, height: 1))
    }

    func close() {
        guard state.isOpen else { return }
        state.isOpen = false
        closedAt = ProcessInfo.processInfo.systemUptime
        session.closed()
        panel?.orderOut(nil)
    }

    private func makePanel() -> GamePanel {
        let panel = GamePanel(frame: CGRect(origin: .zero, size: Self.panelSize))
        panel.delegate = self
        panel.onKey = { [weak self] in self?.handle($0) ?? false }
        panel.show(MacGameScreen(session: session, state: state) { [weak self] in self?.close() })
        return panel
    }

    /// A click elsewhere puts the game away. Opening the app while it is already in front also takes
    /// the keyboard for a moment, with no other app involved, so then the panel takes it back.
    func windowDidResignKey(_ notification: Notification) {
        guard NSApp.isActive else { return close() }
        DispatchQueue.main.async { [weak self] in
            guard let self, state.isOpen else { return }
            if NSApp.isActive { panel?.makeKey() } else { close() }
        }
    }

    @objc private func otherAppActivated(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if app != .current { close() }
    }

    // MARK: Keys

    private func handle(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        switch event.keyCode {
        case 49: // Space
            if !event.isARepeat { session.space() }
        case 53: // Esc
            guard !event.isARepeat else { return true }
            // Nothing is moving before the first launch, so there is nothing to pause.
            if session.stage == .playing, session.hasLaunched { session.pause() } else { close() }
        default:
            return false
        }
        return true
    }
}

// MARK: - Windows

/// Floats over the menu bar on every desktop, without bringing the app forward.
class NotchPanel: NSPanel {
    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .mainMenu + 3
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }

    /// AppKit would push the window down, below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The panel with the game. It takes the keyboard while it is open.
final class GamePanel: NotchPanel {
    var onKey: ((NSEvent) -> Bool)?
    private let shape = CAShapeLayer()

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey?(event) == true { return }
        super.sendEvent(event)
    }

    func show(_ content: some View) {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.mask = shape
        let host = FirstClickHostingView(rootView: content)
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        contentView = container
    }

    /// Drops down out of the notch, or just appears with Reduce Motion.
    func reveal(from notch: CGSize) {
        guard let bounds = contentView?.bounds else { return }
        let start = CGRect(
            x: bounds.midX - notch.width / 2, y: bounds.maxY - notch.height, width: notch.width, height: notch.height
        )
        shape.path = Self.outline(bounds, radius: 24)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let drop = CABasicAnimation(keyPath: "path")
        drop.fromValue = Self.outline(start, radius: min(10, notch.height / 2))
        drop.duration = 0.28
        drop.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
        shape.add(drop, forKey: "drop")
    }

    /// Square at the top, against the edge of the screen, and round at the bottom.
    private static func outline(_ rect: CGRect, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: radius)
        path.closeSubpath()
        return path
    }
}

/// The panel is often opened from another app, and its first click has to count.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Black on black, so it can't be seen until the pointer is on it.
private struct NotchButton: View {
    let notch: CGSize
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10)
                .fill(.black)
                .frame(width: notch.width + (isHovered ? 12 : 0), height: notch.height + (isHovered ? 5 : 0))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .accessibilityLabel("Play Contribrick")
    }
}
