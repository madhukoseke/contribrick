import AppKit

@main
enum NotchApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        // `delegate` is weak, so hold on to it until the app quits.
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = NotchController(session: MacSession())
        self.controller = controller
        addMenuBarIcon()
        // Nothing else would show that the app is running.
        controller.open()
    }

    /// Opening the app again from Finder shows the game.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.open()
        return false
    }

    private func addMenuBarIcon() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "square.grid.3x3.fill", accessibilityDescription: "Contribrick"
        )
        item.button?.target = self
        item.button?.action = #selector(iconClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
    }

    @objc private func iconClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            controller?.toggle(on: statusItem?.button?.window?.screen)
        }
    }

    private func showMenu() {
        controller?.close()
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Contribrick", action: #selector(NSApplication.terminate), keyEquivalent: "")
        // With a menu set, a click opens it. Taken away again so the next left click plays.
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }
}
