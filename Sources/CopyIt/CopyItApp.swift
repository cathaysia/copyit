import AppKit

@main
struct CopyItApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let clipboardMonitor = ClipboardMonitor()
    private let dragWindowController = DragDropWindowController()
    private var statusItem: NSStatusItem?
    private var statusMenuItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        clipboardMonitor.onStateChange = { [weak self] state in
            self?.render(state: state)
        }
        clipboardMonitor.start()
        dragWindowController.showWindow(nil)
        render(state: .idle)
    }

    func applicationWillTerminate(_ notification: Notification) {
        clipboardMonitor.stop()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "CopyIt"

        let menu = NSMenu()
        let statusMenuItem = NSMenuItem(title: "Status: idle", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(
            withTitle: "Show Window",
            action: #selector(showWindow),
            keyEquivalent: ""
        )
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit CopyIt",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        item.menu = menu
        statusItem = item
        self.statusMenuItem = statusMenuItem
    }

    private func render(state: ClipboardMonitorState) {
        guard let button = statusItem?.button else { return }

        switch state {
        case .idle:
            button.title = "CopyIt"
            button.toolTip = "Watching clipboard for URLs"
            statusMenuItem?.title = "Status: idle"
            dragWindowController.update(url: nil)
        case .armed(let url):
            button.title = "CopyIt Ready"
            button.toolTip = "Drag the prepared file into Finder or the Desktop"
            statusMenuItem?.title = "Ready: \(url.lastPathComponent.isEmpty ? url.absoluteString : url.lastPathComponent)"
            dragWindowController.update(url: url)
            dragWindowController.showWindow(nil)
            dragWindowController.window?.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc
    private func showWindow() {
        dragWindowController.showWindow(nil)
        dragWindowController.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc
    private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
