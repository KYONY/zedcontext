import AppKit

/// Builds the dropdown NSMenu: active header → quota row → rate limits →
/// spend → project list → actions. Colored dots mirror the traffic-light tint.
final class MenuBuilder {
    /// Callbacks the AppDelegate wires up.
    var onRefresh: (() -> Void)?
    var onPin: ((String?) -> Void)?
    var onOpenClaude: (() -> Void)?
    var onQuit: (() -> Void)?

    private var pinnedSessionId: String?

    func setPinned(_ id: String?) { pinnedSessionId = id }

    func build(_ snap: Snapshot) -> NSMenu {
        let menu = NSMenu()

        // --- Full status line (exact mirror of the terminal) ---
        let lineItem = NSMenuItem(title: "statusline", action: nil, keyEquivalent: "")
        lineItem.attributedTitle = StatusLineRenderer.attributed(
            snap, font: .monospacedSystemFont(ofSize: 12, weight: .regular))
        menu.addItem(lineItem)
        menu.addItem(.separator())

        // --- Active header ---
        if let a = snap.active {
            let stale = snap.activeIsStale ? "  (stale)" : ""
            let count = snap.activeCount > 1 ? "  ⚡\(snap.activeCount) active" : ""
            let src = "  [\(snap.activeSource.label)\(snap.activeSource == .cli ? "" : ", est.")]"
            menu.addItem(header("\(a.projectName)\(src)\(stale)\(count)"))
            menu.addItem(info("\(a.modelShort)  ·  \(Int(a.contextUsedPercent.rounded()))% ctx  ·  $\(String(format: "%.2f", a.sessionCostUsd))"))
            if let sid = a.sessionId {
                menu.addItem(info("session \(sid.prefix(8))"))
            }
        } else {
            menu.addItem(header("No active session"))
        }
        menu.addItem(.separator())

        // --- Agents / sources (selectable) ---
        if snap.candidates.count > 1 || snap.candidates.contains(where: { $0.source != .cli }) {
            menu.addItem(sectionLabel("Agents (click to pin)"))
            for c in snap.candidates.prefix(10) {
                let mark = c.isActive ? "● " : "   "
                let pct = Int(c.state.contextUsedPercent.rounded())
                let cost = String(format: "$%.2f", c.state.sessionCostUsd)
                let title = "\(mark)\(c.source.label): \(c.state.projectName)  \(pct)% \(cost)\(c.estimated ? " ~" : "")"
                let item = NSMenuItem(title: title, action: #selector(Target.pin), keyEquivalent: "")
                item.target = target
                item.representedObject = c.isActive && pinnedSessionId == c.sessionId ? nil : c.sessionId
                item.state = (pinnedSessionId == c.sessionId) ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        // --- Quota row (GQ/CB/MI/G/Tv) ---
        if !snap.quotas.isEmpty {
            menu.addItem(sectionLabel("API quotas (remaining)"))
            for q in snap.quotas {
                let detail = q.detail.map { " \($0)" } ?? ""
                menu.addItem(dot(q.severity, "\(q.label): \(Int(q.remainingPct))%\(detail)"))
            }
            menu.addItem(.separator())
        }

        // --- Claude rate limits ---
        if !snap.rateLimits.isEmpty {
            menu.addItem(sectionLabel("Claude rate limit (remaining)"))
            for w in snap.rateLimits {
                let reset = w.resetText.map { " · resets \($0)" } ?? ""
                menu.addItem(dot(w.severity, "\(w.label): \(Int(w.remainingPct))%\(reset)"))
            }
            menu.addItem(.separator())
        }

        // --- Spend ---
        let s = snap.spend
        menu.addItem(sectionLabel("Spend"))
        menu.addItem(info(String(format: "session $%.2f   ·   d $%.0f   w $%.0f   m $%.0f",
                                  s.session, s.day, s.week, s.month)))
        var models: [String] = []
        if s.opus > 0.005 { models.append(String(format: "O $%.1f", s.opus)) }
        if s.sonnet > 0.005 { models.append(String(format: "S $%.1f", s.sonnet)) }
        if s.haiku > 0.005 { models.append(String(format: "H $%.1f", s.haiku)) }
        if !models.isEmpty { menu.addItem(info("month by model: " + models.joined(separator: "  "))) }
        var gem: [String] = []
        if s.geminiFlash > 0.01 { gem.append(String(format: "F $%.2f", s.geminiFlash)) }
        if s.geminiPro > 0.01 { gem.append(String(format: "P $%.2f", s.geminiPro)) }
        if !gem.isEmpty { menu.addItem(info("Gemini month: " + gem.joined(separator: "  "))) }
        menu.addItem(.separator())

        // --- Project list ---
        if !snap.projects.isEmpty {
            menu.addItem(sectionLabel("Projects (lifetime $)"))
            for p in snap.projects.prefix(15) {
                let mark = p.isActive ? "● " : "   "
                let item = NSMenuItem(title: String(format: "\(mark)%@   $%.2f", p.name, p.costUsd),
                                      action: nil, keyEquivalent: "")
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        // --- Actions ---
        if pinnedSessionId != nil {
            let unpin = NSMenuItem(title: "Unpin (auto-follow active)", action: #selector(Target.pin), keyEquivalent: "")
            unpin.target = target
            unpin.representedObject = nil   // nil → clears the pin
            menu.addItem(unpin)
        }
        let refresh = NSMenuItem(title: "Refresh now", action: #selector(Target.refresh), keyEquivalent: "r")
        refresh.target = target
        menu.addItem(refresh)
        let open = NSMenuItem(title: "Open ~/.claude", action: #selector(Target.openClaude), keyEquivalent: "")
        open.target = target
        menu.addItem(open)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit", action: #selector(Target.quit), keyEquivalent: "q")
        quit.target = target
        menu.addItem(quit)

        return menu
    }

    // MARK: item factories
    private func header(_ s: String) -> NSMenuItem {
        let i = NSMenuItem(title: s, action: nil, keyEquivalent: "")
        i.attributedTitle = NSAttributedString(string: s, attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
        return i
    }
    private func sectionLabel(_ s: String) -> NSMenuItem {
        let i = NSMenuItem(title: s, action: nil, keyEquivalent: "")
        i.attributedTitle = NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: NSColor.secondaryLabelColor,
        ])
        return i
    }
    private func info(_ s: String) -> NSMenuItem {
        let i = NSMenuItem(title: s, action: nil, keyEquivalent: "")
        i.attributedTitle = NSAttributedString(string: s, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular),
        ])
        return i
    }
    private func dot(_ sev: Severity, _ s: String) -> NSMenuItem {
        let i = NSMenuItem(title: s, action: nil, keyEquivalent: "")
        let str = NSMutableAttributedString(string: "● ", attributes: [.foregroundColor: sev.color])
        str.append(NSAttributedString(string: s, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.labelColor,
        ]))
        i.attributedTitle = str
        return i
    }

    // MARK: action target (Obj-C selector bridge)
    private lazy var target = Target(owner: self)
    final class Target: NSObject {
        weak var owner: MenuBuilder?
        init(owner: MenuBuilder) { self.owner = owner }
        @objc func refresh() { owner?.onRefresh?() }
        @objc func openClaude() { owner?.onOpenClaude?() }
        @objc func quit() { owner?.onQuit?() }
        @objc func pin(_ sender: NSMenuItem) { owner?.onPin?(sender.representedObject as? String) }
    }
}
