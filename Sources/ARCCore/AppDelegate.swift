import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let menuBuilder = MenuBuilder()
    private var coordinator: RefreshCoordinator!
    private var latest = Snapshot()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "…"

        menuBuilder.onRefresh = { [weak self] in self?.coordinator.refreshNow() }
        menuBuilder.onOpenClaude = {
            NSWorkspace.shared.open(Paths.claude)
        }
        menuBuilder.onQuit = { NSApp.terminate(nil) }
        menuBuilder.onPin = { [weak self] sid in
            self?.coordinator.pinnedSessionId = sid
            self?.menuBuilder.setPinned(sid)
            self?.coordinator.refreshNow()
        }

        coordinator = RefreshCoordinator(interval: 4) { [weak self] snap in
            self?.render(snap)
        }
        coordinator.start()
        Log.info("AgentResourceCounter started")
    }

    private func render(_ snap: Snapshot) {
        latest = snap
        statusItem.button?.attributedTitle = BarRenderer.title(for: snap)
        // Rebuild the menu so it reflects the latest snapshot when opened.
        statusItem.menu = menuBuilder.build(snap)
    }
}
