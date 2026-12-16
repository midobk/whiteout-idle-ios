import Foundation

/// Display only. Truncating keeps the wallet below the next purchase
/// threshold until the player has actually earned that amount.
enum CampMoney {
    static func exact(_ amount: CampBalance) -> String {
        if amount.spendable < Int.max { return "$" + amount.spendable.formatted(.number) }
        return "$" + amount.digits(separator: Locale.current.groupingSeparator ?? ",")
    }

    static func compact(_ amount: CampBalance) -> String {
        guard amount.spendable >= 10_000 else { return exact(amount) }
        return abbreviated(digits: amount.digits())
    }

    /// Work with base-ten digits so late-game suffixes don't depend on
    /// floating-point precision or the word size of the current save format.
    static func abbreviated(digits: String) -> String {
        let group = (digits.count - 1) / 3
        let count = digits.count - group * 3
        let whole = digits.prefix(count)
        var fraction = digits.dropFirst(count).prefix(count == 1 ? 2 : 1)
        while fraction.last == "0" { fraction = fraction.dropLast() }
        let decimal = fraction.isEmpty ? "" : "." + fraction
        return "$" + whole + decimal + suffix(group)
    }

    private static func suffix(_ group: Int) -> String {
        switch group {
        case 0: return ""
        case 1: return "K"
        case 2: return "M"
        case 3: return "B"
        case 4: return "T"
        default:
            // Start at AA, then AB ... AZ, BA ... ZZ, AAA ...
            var index = group - 5 + 27
            var result = ""
            while index > 0 {
                index -= 1
                result.insert(Character(UnicodeScalar(65 + index % 26)!), at: result.startIndex)
                index /= 26
            }
            return result
        }
    }
}
