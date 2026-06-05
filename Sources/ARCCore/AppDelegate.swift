import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let menuBuilder = MenuBuilder()
    private var coordinator: RefreshCoordinator!
    private var latest = Snapshot()

    /// Master preference: show metric text next to the gauge in the bar.
    /// Off by default — at login the bar shows just the gauge icon.
    private static let showBarTextKey = "showBarText"
    /// Which metric segments the bar text contains (persisted as an OptionSet rawValue).
    private static let barSegmentsKey = "barSegments"

    private var showBarText = UserDefaults.standard.bool(forKey: AppDelegate.showBarTextKey)
    private var barSegments: StatusLineRenderer.Segments = {
        let d = UserDefaults.standard
        // First run (key absent) → default to all bar-selectable segments.
        guard d.object(forKey: AppDelegate.barSegmentsKey) != nil else { return .barSelectable }
        return StatusLineRenderer.Segments(rawValue: d.integer(forKey: AppDelegate.barSegmentsKey))
            .intersection(.barSelectable)
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = BarRenderer.contextGauge(percent: 0)
        statusItem.button?.imagePosition = .imageOnly

        menuBuilder.showBarText = showBarText
        menuBuilder.barSegments = barSegments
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
        menuBuilder.onToggleBarText = { [weak self] in
            guard let self else { return }
            self.showBarText.toggle()
            UserDefaults.standard.set(self.showBarText, forKey: AppDelegate.showBarTextKey)
            self.menuBuilder.showBarText = self.showBarText
            self.render(self.latest)
        }
        menuBuilder.onToggleSegment = { [weak self] seg in
            guard let self else { return }
            if self.barSegments.contains(seg) { self.barSegments.subtract(seg) }
            else { self.barSegments.insert(seg) }
            UserDefaults.standard.set(self.barSegments.rawValue, forKey: AppDelegate.barSegmentsKey)
            self.menuBuilder.barSegments = self.barSegments
            self.render(self.latest)
        }

        coordinator = RefreshCoordinator(interval: 4) { [weak self] snap in
            self?.render(snap)
        }
        coordinator.start()
        Log.info("ZedContext started")
    }

    private func render(_ snap: Snapshot) {
        latest = snap
        guard let button = statusItem.button else { return }

        // Gauge always reflects the active Zed thread's context fill.
        button.image = BarRenderer.contextGauge(percent: snap.active?.contextUsedPercent ?? 0)

        // Metric text only when the master toggle is on; fall back to icon-only
        // when nothing renders (no active thread / no data for the chosen segments).
        let title = showBarText ? BarRenderer.title(for: snap, segments: barSegments) : NSAttributedString()
        if title.length > 0 {
            button.attributedTitle = title
            button.imagePosition = .imageTrailing   // text first, gauge logo on the right
        } else {
            button.attributedTitle = NSAttributedString(string: "")
            button.imagePosition = .imageOnly
        }

        // Rebuild the menu so it reflects the latest snapshot when opened.
        statusItem.menu = menuBuilder.build(snap)
    }
}
