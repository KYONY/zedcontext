import Foundation

/// Per-1M-token USD pricing, mirrored from statusline-command.sh.
/// [FACT: pricing-table] — if these drift, statusline-command.sh and this file
/// must change together (documented coupling in docs/pricing-and-schema.md).
enum Pricing {
    // Claude (input, output, cacheWrite, cacheRead) per 1M tokens.
    static func claudeCost(model: String, input: Double, output: Double,
                           cacheWrite: Double, cacheRead: Double) -> Double {
        let m = model.lowercased()
        let p: (Double, Double, Double, Double)
        if m.contains("opus")        { p = (5, 25, 6.25, 0.5) }
        else if m.contains("sonnet") { p = (3, 15, 3.75, 0.3) }
        else if m.contains("haiku")  { p = (1, 5, 1.25, 0.1) }
        else { return 0 }
        return (input * p.0 + output * p.1 + cacheWrite * p.2 + cacheRead * p.3) / 1_000_000
    }

    // Gemini (input, output+thinking) per 1M tokens.
    static func geminiFlash(input: Double, output: Double) -> Double {
        (input * 0.30 + output * 2.50) / 1_000_000
    }
    static func geminiPro(input: Double, output: Double) -> Double {
        (input * 1.25 + output * 10.00) / 1_000_000
    }
}

/// Reads a file only when its mtime changed since last read; otherwise returns
/// the cached transform. Keeps the 4s timer cheap on MB-scale logs (SC6).
final class MTimeCache<T> {
    private let url: URL
    private let transform: (Data) -> T?
    private var lastMTime: Date?
    private var cached: T?

    init(url: URL, transform: @escaping (Data) -> T?) {
        self.url = url
        self.transform = transform
    }

    /// Returns the parsed value, re-parsing only if the file changed.
    /// Returns nil if the file is missing/unreadable/unparseable.
    func value() -> T? {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let mtime = attrs[.modificationDate] as? Date else {
            return nil   // missing file → segment omitted by caller
        }
        if let last = lastMTime, last == mtime, let c = cached {
            return c
        }
        guard let data = try? Data(contentsOf: url) else { return nil }
        let v = transform(data)
        lastMTime = mtime
        cached = v
        return v
    }
}

/// Small JSON helpers tolerant of string-or-number fields (quota files store
/// numbers as strings, e.g. "x-ratelimit-limit-requests": "1000").
enum JSONNum {
    static func double(_ any: Any?) -> Double? {
        switch any {
        case let d as Double: return d
        case let i as Int: return Double(i)
        case let s as String: return Double(s)
        case let n as NSNumber: return n.doubleValue
        default: return nil
        }
    }
}

extension URL {
    var mtime: Date? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }
}
