import Foundation

/// CLT-compatible self-tests (no XCTest dependency). Returns the failure count.
/// Lives inside ARCCore so it has internal access to all types under test.
public func runSelfTests() -> Int {
    var failures = 0, passed = 0
    func check(_ cond: Bool, _ msg: String, line: UInt = #line) {
        if cond { passed += 1 } else { failures += 1; print("✗ FAIL: \(msg)  (line \(line))") }
    }
    func eq<T: Equatable>(_ a: T, _ b: T, _ msg: String, line: UInt = #line) {
        check(a == b, "\(msg) — got \(a), expected \(b)", line: line)
    }
    func close(_ a: Double, _ b: Double, _ msg: String, tol: Double = 0.0001, line: UInt = #line) {
        check(abs(a - b) < tol, "\(msg) — got \(a), expected \(b)", line: line)
    }

    let stateFull = """
    {"session_id":"abc123def4567890","transcript_path":"/x/abc.jsonl",
     "model":{"id":"claude-opus-4-8[1m]"},
     "workspace":{"project_dir":"/Volumes/RnD/RnD/Development/macOS/agent_resource_counter"},
     "context_window":{"context_window_size":1000000,"used_percentage":10.5},
     "cost":{"total_cost_usd":2.39,"total_duration_ms":5066000},
     "rate_limits":{"five_hour":{"used_percentage":1.0,"resets_at":9999999999},
                    "seven_day":{"used_percentage":10.0,"resets_at":9999999999}}}
    """
    let stateTrunc = #"{"session_id":"trunc999","model":{"id":"claude-sonnet-4-6"},"cost":{"total_cost_usd":0.42}}"#

    // StatuslineState — full decode
    if let s = StatuslineState.decode(from: Data(stateFull.utf8)) {
        eq(s.sessionId, "abc123def4567890", "full.sessionId")
        eq(s.projectName, "agent_resource_counter", "full.projectName")
        close(s.contextUsedPercent, 10.5, "full.ctx%")
        close(s.sessionCostUsd, 2.39, "full.cost")
        eq(s.modelShort, "O4.8", "full.modelShort")
        eq(s.contextWindow?.contextWindowSize, 1_000_000, "full.windowSize")
        close(s.rateLimits?.sevenDay?.usedPercentage ?? -1, 10.0, "full.7d.used")
    } else { check(false, "full state failed to decode") }

    // StatuslineState — truncated (graceful-degrade, SC5)
    if let s = StatuslineState.decode(from: Data(stateTrunc.utf8)) {
        eq(s.sessionId, "trunc999", "trunc.sessionId")
        eq(s.projectName, "unknown", "trunc.projectName default")
        close(s.contextUsedPercent, 0, "trunc.ctx% default")
        close(s.sessionCostUsd, 0.42, "trunc.cost")
        eq(s.modelShort, "S4.6", "trunc.modelShort")
    } else { check(false, "trunc state failed to decode") }

    check(StatuslineState.decode(from: Data("not json".utf8)) == nil, "garbage decode → nil")

    // Pricing (mirror statusline-command.sh)
    close(Pricing.claudeCost(model: "claude-opus-4-8", input: 1_000_000, output: 1_000_000, cacheWrite: 0, cacheRead: 0), 30, "opus 1M in+out = 30")
    close(Pricing.claudeCost(model: "opus", input: 0, output: 0, cacheWrite: 0, cacheRead: 1_000_000), 0.5, "opus cache-read 1M = 0.5")
    close(Pricing.geminiFlash(input: 1_000_000, output: 1_000_000), 2.80, "gemini flash 1M = 2.80")
    close(Pricing.geminiPro(input: 1_000_000, output: 1_000_000), 11.25, "gemini pro 1M = 11.25")

    // Severity thresholds
    check(Severity.forRemaining(80) == .ok, "sev 80 ok")
    check(Severity.forRemaining(50.0001) == .ok, "sev 50.0001 ok")
    check(Severity.forRemaining(50) == .warn, "sev 50 warn")
    check(Severity.forRemaining(21) == .warn, "sev 21 warn")
    check(Severity.forRemaining(20) == .critical, "sev 20 critical")
    check(Severity.forRemaining(0) == .critical, "sev 0 critical")

    // Rate-limit windows + reset formatting (Task 9)
    let now = Date().timeIntervalSince1970
    var s = StatuslineState()
    // +30s buffer so integer-division truncation (faithful to the CLI's `date` math)
    // lands on the intended hour/minute rather than one tick below.
    s.rateLimits = .init(
        fiveHour: .init(usedPercentage: 1, resetsAt: now + 4 * 3600 + 12 * 60 + 30),
        sevenDay: .init(usedPercentage: 10, resetsAt: now + 2 * 86400 + 21 * 3600 + 30))
    let w = RefreshCoordinator.rateLimits(from: s)
    eq(w.count, 2, "rl window count")
    if let sd = w.first(where: { $0.label == "7d" }) {
        close(sd.remainingPct, 90, "7d remaining"); eq(sd.resetText, "2d21h", "7d reset")
    } else { check(false, "no 7d window") }
    if let fh = w.first(where: { $0.label == "5h" }) {
        close(fh.remainingPct, 99, "5h remaining"); eq(fh.resetText, "4h12m", "5h reset")
    } else { check(false, "no 5h window") }
    check(RefreshCoordinator.rateLimits(from: StatuslineState()).isEmpty, "no rate_limits → empty")

    print("\n\(passed) passed, \(failures) failed")
    return failures
}
