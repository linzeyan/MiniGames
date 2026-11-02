import Foundation

/// Short labels for the huge numbers idle games grow: whole numbers below
/// 1000, then three significant digits with K, M, B, T, aa, ab … az, ba …
/// (`1.23K`, `45.6M`, `789aa`).
enum IdleNumber {
    private static let named = ["K", "M", "B", "T"]

    static func format(_ value: Double) -> String {
        guard value.isFinite else { return value < 0 ? "-∞" : "∞" }
        let sign = value < 0 ? "-" : ""
        let magnitude = abs(value)
        if magnitude.rounded() < 1000 {
            let whole = Int(magnitude.rounded())
            return whole == 0 ? "0" : sign + String(whole)
        }
        var tier = Int(log10(magnitude) / 3)
        var mantissa = magnitude / pow(1000, Double(tier))
        var decimals = mantissa >= 100 ? 0 : mantissa >= 10 ? 1 : 2
        let scale = pow(10, Double(decimals))
        mantissa = (mantissa * scale).rounded() / scale
        // Rounding can carry into the next tier: 999,500 is 1.00M, not 1000K.
        // The same check catches log10 landing a hair under a power of 1000.
        if mantissa >= 1000 {
            tier += 1
            mantissa /= 1000
            decimals = 2
        }
        return sign + String(format: "%.\(decimals)f", mantissa) + suffix(tier)
    }

    /// 1 → K … 4 → T, then two letters: 5 → aa, 6 → ab, 30 → az, 31 → ba.
    private static func suffix(_ tier: Int) -> String {
        if tier <= named.count { return named[tier - 1] }
        let index = tier - named.count - 1
        let letters = Array("abcdefghijklmnopqrstuvwxyz")
        return String([letters[index / 26 % 26], letters[index % 26]])
    }
}
