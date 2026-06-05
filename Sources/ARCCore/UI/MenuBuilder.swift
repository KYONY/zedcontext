import AppKit

/// Builds the dropdown NSMenu: active header → quota row → rate limits →
/// spend → project list → actions. Colored dots mirror the traffic-light tint.
final class MenuBuilder {
    /// Callbacks the AppDelegate wires up.
    var onRefresh: (() -> Void)?
    var onPin: ((String?) -> Void)?
    var onOpenClaude: (() -> Void)?
    var onQuit: (() -> Void)?
    var onToggleBarText: (() -> Void)?
    var onToggleSegment: ((StatusLineRenderer.Segments) -> Void)?

    /// Mirror the AppDelegate preferences so checkmarks render correctly.
    var showBarText = false
    var barSegments: StatusLineRenderer.Segments = []

    private var pinnedSessionId: String?

    func setPinned(_ id: String?) { pinnedSessionId = id }

    /// Segments offered as bar toggles, in display order.
    private static let barSegmentItems: [(StatusLineRenderer.Segments, String)] = [
        (.context,    "Context %"),
        (.modelCost,  "Model + cost"),
        (.rateLimits, "Claude rate limit (5h/7d)"),
        (.quotas,     "API quotas (Groq/Cerebras/Mistral/Gemini/Tavily/GitHub)"),
    ]

    func build(_ snap: Snapshot) -> NSMenu {
        let menu = NSMenu()

        // --- Menu-bar display controls (top of the menu) ---
        let barText = NSMenuItem()
        let toggleView = SwitchMenuItemView(title: "Show in menu bar", isOn: showBarText)
        toggleView.onChange = { [weak self] _ in self?.onToggleBarText?() }
        barText.view = toggleView
        menu.addItem(barText)
        for (seg, label) in Self.barSegmentItems {
            let item = NSMenuItem(title: "    \(label)", action: #selector(Target.toggleSegment), keyEquivalent: "")
            item.target = target
            item.tag = seg.rawValue
            item.state = barSegments.contains(seg) ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())

        // --- Full status line (exact mirror of the terminal) ---
        let lineItem = NSMenuItem(title: "statusline", action: nil, keyEquivalent: "")
        lineItem.attributedTitle = StatusLineRenderer.attributed(
            snap, font: .monospacedSystemFont(ofSize: 12, weight: .regular))
        menu.addItem(lineItem)
        menu.addItem(.separator())

        // --- Active header (the live Zed thread) ---
        if let a = snap.active {
            let title = snap.candidates.first(where: { $0.isActive })?.title
            let name = (title?.isEmpty == false ? title! : a.projectName)
            let stale = snap.activeIsStale ? "  (stale)" : ""
            let count = snap.activeCount > 1 ? "  ⚡\(snap.activeCount) active" : ""
            menu.addItem(header("\(name)\(stale)\(count)"))
            menu.addItem(info("\(a.modelShort)  ·  \(Int(a.contextUsedPercent.rounded()))% ctx  ·  $\(String(format: "%.2f", a.sessionCostUsd))"))
            if let sid = a.sessionId {
                menu.addItem(info("session \(sid.prefix(8))"))
            }
        } else {
            menu.addItem(header("No active Zed thread"))
        }
        menu.addItem(.separator())

        // --- Zed threads (selectable; pin to follow a specific one) ---
        if snap.candidates.count > 1 {
            menu.addItem(sectionLabel("Zed threads (click to pin)"))
            for c in snap.candidates.prefix(10) {
                let mark = c.isActive ? "● " : "   "
                let pct = Int(c.state.contextUsedPercent.rounded())
                let cost = String(format: "$%.2f", c.state.sessionCostUsd)
                let name = (c.title?.isEmpty == false ? c.title! : c.state.projectName)
                let title = "\(mark)\(name)  \(pct)% \(cost)"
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
        @objc func toggleBarText() { owner?.onToggleBarText?() }
        @objc func toggleSegment(_ sender: NSMenuItem) {
            owner?.onToggleSegment?(StatusLineRenderer.Segments(rawValue: sender.tag))
        }
        @objc func pin(_ sender: NSMenuItem) { owner?.onPin?(sender.representedObject as? String) }
    }
}

/// A menu-item view with a leading label and a trailing `NSSwitch`, so the
/// "Show in menu bar" control reads as a real toggle instead of a checkmark.
/// The menu stays open on flip so the segment sub-items can be adjusted too.
final class SwitchMenuItemView: NSView {
    private let toggle = NSSwitch()
    var onChange: ((Bool) -> Void)?

    init(title: String, isOn: Bool) {
        super.init(frame: NSRect(x: 0, y: 0, width: 280, height: 30))
        autoresizingMask = [.width]   // let NSMenu stretch us to its content width

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13)
        label.translatesAutoresizingMaskIntoConstraints = false
        toggle.state = isOn ? .on : .off
        toggle.target = self
        toggle.action = #selector(flip)
        toggle.translatesAutoresizingMaskIntoConstraints = false

        addSubview(label)
        addSubview(toggle)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            // Switch sits right after the label, not pinned to the far right.
            toggle.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 8),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
            toggle.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func flip() { onChange?(toggle.state == .on) }
}
