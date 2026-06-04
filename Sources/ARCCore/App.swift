import AppKit

/// Boots the app. `--dump` runs one read tick against live ~/.claude data and
/// prints a text snapshot (CLI diagnostic / smoke check), then exits.
/// Otherwise runs the menu-bar app as .accessory (no Dock icon).
public func runApp() -> Never {
    if CommandLine.arguments.contains("--dump") {
        printSnapshot()
        exit(0)
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = AppDelegate()
    app.delegate = delegate
    objc_setAssociatedObject(app, &delegateKey, delegate, .OBJC_ASSOCIATION_RETAIN)
    app.run()
    exit(0)
}

private var delegateKey: UInt8 = 0

/// Text dump of one snapshot — exercises every reader end-to-end.
public func printSnapshot() {
    let coord = RefreshCoordinator()
    let s = coord.snapshotOnce()
    print("=== Agent Resource Counter — snapshot ===")
    print("statusline     : " + StatusLineRenderer.plain(s))
    if let a = s.active {
        print("active project : \(a.projectName)  [\(s.activeSource.label)]\(s.activeIsStale ? " (stale)" : "")  [\(s.activeCount) recently active]")
        print("model / ctx / $ : \(a.modelShort)  \(Int(a.contextUsedPercent.rounded()))%  $\(String(format: "%.2f", a.sessionCostUsd))")
        print("session id      : \(a.sessionId ?? "-")")
    } else {
        print("active project : <none recently active>")
    }
    if !s.candidates.isEmpty {
        print("agents         :")
        for c in s.candidates.prefix(10) {
            print(String(format: "  %@ %-10@ %-22@ %3d%% $%.2f%@",
                         c.isActive ? "●" : " ", c.source.label as NSString,
                         c.state.projectName as NSString,
                         Int(c.state.contextUsedPercent.rounded()), c.state.sessionCostUsd,
                         c.estimated ? " ~est" : ""))
        }
    }
    print("quotas         : " + (s.quotas.isEmpty ? "<none>" :
        s.quotas.map { "\($0.label):\(Int($0.remainingPct))%\($0.detail.map { " (\($0))" } ?? "")\($0.stale ? "~" : "")" }.joined(separator: "  ")))
    print("rate limits    : " + (s.rateLimits.isEmpty ? "<none>" :
        s.rateLimits.map { "\($0.label):\(Int($0.remainingPct))%\($0.resetText.map { " r=\($0)" } ?? "")" }.joined(separator: "  ")))
    let sp = s.spend
    print(String(format: "spend          : session $%.2f  d $%.2f  w $%.2f  m $%.2f", sp.session, sp.day, sp.week, sp.month))
    print(String(format: "  by model     : O $%.2f  S $%.2f  H $%.2f   Gemini F $%.2f  P $%.2f", sp.opus, sp.sonnet, sp.haiku, sp.geminiFlash, sp.geminiPro))
    print("projects (top) :")
    for p in s.projects.prefix(8) {
        print(String(format: "  %@ %@  $%.2f", p.isActive ? "●" : " ", p.name, p.costUsd))
    }
}
