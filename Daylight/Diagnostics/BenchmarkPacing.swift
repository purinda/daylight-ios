#if DAYLIGHT_SESSION_DIAGNOSTICS
extension Array where Element == Double {
    func percentile(_ p: Int) -> Double? {
        isEmpty ? nil : sorted()[(count * p + 99) / 100 - 1]
    }
}

struct BenchmarkPacing {
    let intervals: [Double]
    let longestGapMs, stalledMs: Double
    let stalls100, stalls250: Int

    init(submitted: [Double], durationMs: Double) {
        intervals = zip(submitted.dropFirst(), submitted).map { $0 - $1 }
        // The gaps across the measurement boundaries are censored. They
        // still count toward freezes, never toward frame interval quantiles.
        let gaps = submitted.isEmpty ? [durationMs] : intervals + [submitted.first ?? 0, durationMs - (submitted.last ?? 0)]
        longestGapMs = gaps.max() ?? 0
        stalls100 = gaps.filter { $0 > 100 }.count
        stalls250 = gaps.filter { $0 > 250 }.count
        stalledMs = gaps.reduce(0) { $0 + max(0, $1 - 100) }
    }
}
#endif
