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

    // TranscriptReader: dedup by requestId, window inference, last-message context.
    do {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("arc-\(UInt32.random(in: 0...999999)).jsonl")
        let lines = [
            #"{"type":"assistant","requestId":"r1","cwd":"/tmp/foo/myproj","message":{"model":"claude-opus-4-8","usage":{"input_tokens":1000,"output_tokens":500,"cache_creation_input_tokens":0,"cache_read_input_tokens":250000}}}"#,
            #"{"type":"assistant","requestId":"r2","message":{"model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":200,"cache_creation_input_tokens":5000,"cache_read_input_tokens":300000}}}"#,
            // duplicate requestId r1 → excluded from cost; it is the LAST msg → drives context.
            #"{"type":"assistant","requestId":"r1","message":{"model":"claude-opus-4-8","usage":{"input_tokens":50000,"output_tokens":10,"cache_creation_input_tokens":0,"cache_read_input_tokens":100000}}}"#,
        ].joined(separator: "\n")
        try? lines.write(to: tmp, atomically: true, encoding: .utf8)
        if let st = TranscriptReader().state(forTranscript: tmp) {
            eq(st.projectName, "myproj", "transcript projectName from cwd")
            // cost = r1(0.1425) + r2(0.18675); duplicate r1 skipped.
            close(st.sessionCostUsd, 0.32925, "transcript cost (dedup by requestId)")
            // last msg ctx = 50000 + 100000 = 150000 → 200k window → 75%
            eq(st.contextWindow?.contextWindowSize, 200_000, "window inferred 200k")
            close(st.contextUsedPercent, 75, "transcript context %")
            check(st.rateLimits == nil, "transcript has no rate limits")
        } else { check(false, "TranscriptReader returned nil") }
        try? FileManager.default.removeItem(at: tmp)
    }

    print("\n\(passed) passed, \(failures) failed")
    return failures
}
