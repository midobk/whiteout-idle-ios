import Foundation

@main
struct CampMoneyTests {
    static func main() {
        for (balance, expected) in [
            (0, "$0"), (9_999, "$" + 9_999.formatted(.number)), (10_000, "$10K"),
            (10_500, "$10.5K"), (100_000, "$100K"), (999_999, "$999.9K"),
            (1_000_000, "$1M"), (1_239_999, "$1.23M"), (10_000_000, "$10M"),
            (100_000_000, "$100M"), (1_000_000_000, "$1B"),
            (1_000_000_000_000, "$1T"), (999_999_999_999_999, "$999.9T"),
            (1_000_000_000_000_000, "$1AA"), (1_000_000_000_000_000_000, "$1AB"),
            (Int.max, "$9.22AB")
        ] {
            precondition(CampMoney.compact(CampBalance(balance)) == expected, "Unexpected wallet text for \(balance)")
        }
        for (group, suffix) in [(7, "AC"), (30, "AZ"), (31, "BA"), (680, "ZZ"), (681, "AAA")] {
            let digits = "1" + String(repeating: "000", count: group)
            precondition(CampMoney.abbreviated(digits: digits) == "$1" + suffix)
        }
        let suite = "frostwood.wallet." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(9_999, forKey: "arcade.money")
        var game = Economy(defaults: defaults)
        precondition(game.money == 9_999)
        game.earn(1)
        game = Economy(defaults: defaults)
        precondition(CampMoney.compact(game.wallet) == "$10K")
        for _ in 0..<125 { game.grantCash(8_000_000_000_000_000_000) }
        game = Economy(defaults: defaults)
        precondition(CampMoney.compact(game.wallet) == "$1AC")
        precondition(game.wallet.digits() == "1000000000000000010000")
        let before = game.wallet
        precondition(game.depositLumber(12) == 12 && game.collect(.lumber) == 12)
        precondition(game.wallet.subtracting(before)?.spendable == 12)
        precondition(game.drainTowardPad(chunk: 25) == 25)
        game = Economy(defaults: defaults)
        precondition(game.wallet.digits() == "1000000000000000009987")
        precondition(game.wallet.subtracting(before) == nil)
        let power = CampBalance(1_000_000_000)
        precondition(power.subtracting(CampBalance(1))?.digits() == "999999999")
        precondition(power.subtracting(power)?.digits() == "0")
        print("Wallet thresholds, suffix rollovers, saving and spending above AB passed")
    }
}
