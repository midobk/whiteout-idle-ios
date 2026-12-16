import Foundation

@main
struct RetirementTests {
    static func buy(_ camp: Economy) {
        let price = camp.currentStep!.price
        camp.grantCash(price)
        precondition(camp.drainTowardPad(chunk: price) == price)
        camp.completeCurrentPad()
    }

    static func main() throws {
        let suite = "frostwood.retirement.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var camp = Economy(defaults: defaults)
        let inventory = CampInventory(planks: 3, meat: 1, larder: 5, oven: 4, counter: 2, fish: 1, health: 5)
        let threshold = Tuning.steps.count + Tuning.frontierCycle.count
        for _ in 1..<threshold { buy(camp) }
        precondition(camp.currentStep?.frontierProject == .openFrontier)
        precondition(!camp.canRetire && !camp.retireCamp())
        buy(camp)
        precondition(camp.canRetire && camp.frontierChapter == 2)

        // Prior snapshots had no bonus fields. Migration must retain the camp.
        let key = "arcade.camp.v1"
        var old = try JSONSerialization.jsonObject(with: defaults.data(forKey: key)!) as! [String: Any]
        for field in ["retirements", "bonusQuarters", "trailblazer"] { old.removeValue(forKey: field) }
        defaults.set(try JSONSerialization.data(withJSONObject: old), forKey: key)
        camp = Economy(defaults: defaults)
        precondition(camp.canRetire && camp.retirements == 0 && !camp.trailblazer)
        let purse = camp.money
        precondition(camp.depositLumber(12) == 12)
        precondition(camp.recordCampMealServed(cash: 6, inventory: inventory, leaveAtCounter: true) == 6)
        camp = Economy(defaults: defaults)
        precondition(camp.money == purse && camp.waiting(.meals) == 6 && camp.waiting(.lumber) == 12)
        precondition(camp.collect(.lumber) == 12 && camp.collect(.lumber) == 0)
        camp = Economy(defaults: defaults)
        precondition(camp.money == purse + 12 && camp.waiting(.meals) == 6)
        camp.campInventory = inventory
        camp.earn(100)
        precondition(camp.drainTowardPad(chunk: 12) == 12)
        precondition(camp.retireCamp(trailblazer: true))
        precondition(!camp.retireCamp() && camp.money == 0 && camp.step == 0)
        camp = Economy(defaults: defaults)
        precondition(camp.waiting(.meals) == 0 && camp.collect(.lumber) == 0)
        precondition(camp.retirements == 1 && camp.incomeBonusPercent == 25 && camp.trailblazer)
        precondition(camp.campInventory == nil && camp.paidIntoCurrentPad == 0 && camp.money == 0)
        precondition(camp.completedSteps.isEmpty && camp.lumberjackCount == 0 && camp.frontierStep == 0)
        precondition(camp.frontierLevel(for: .openFrontier) == 0 && !camp.canRetire)
        precondition(camp.earn(3) == 3)
        camp = Economy(defaults: defaults)
        precondition(camp.incomeQuote(1) == 2 && camp.incomeQuote(1) == 2 && camp.money == 3)
        camp.grantCash(12)
        precondition(camp.money == 15 && camp.earn(1) == 2 && camp.money == 17)
        for _ in 0..<4 { buy(camp) }
        let later = Date().addingTimeInterval(3_600)
        precondition(camp.claimSled(now: later) == 12)
        precondition(camp.recordChiefHuntWin(cash: 8, inventory: inventory, now: later).totalCash == 10)
        for _ in 0..<3 {
            precondition(camp.recordCampMealServed(cash: 4, inventory: inventory, now: later) == 5)
        }
        precondition(camp.claimOfflineLumberCash(now: later.addingTimeInterval(7_200)) == 105)
        precondition(camp.reserveHornReward(token: "ad", now: later) && camp.earnHornReward(token: "ad", now: later))
        for _ in 0..<64 {
            if camp.frontierTrialActive { break }
            buy(camp)
        }
        precondition(camp.frontierTrialActive && camp.canRetire)
        camp.recordTrialBearHunt()
        camp.recordTrialMealServed()
        camp.recordTrialLumberShipment()
        precondition(camp.retireCamp())
        camp = Economy(defaults: defaults)
        precondition(!camp.trailblazer && camp.retirements == 2 && camp.incomeBonusPercent == 50)
        precondition(camp.money == 0 && camp.earn(8) == 12)
        precondition(camp.trialBearHunts == 0 && camp.trialMealsServed == 0 && camp.trialLumberShipments == 0)
        precondition(camp.currentExpeditionRun == nil && camp.expeditionLocation == .camp && !camp.expeditionUnlocked)
        let rewards = camp.campRewardsStatus(now: later)
        precondition(rewards.orenSignEarned && !rewards.orenHired && rewards.offlineReceipt == nil)
        precondition(rewards.horn.marksRemaining == 1)
        precondition(!rewards.horn.isAttracting)
        buy(camp)
        precondition(camp.claimSled(now: later) == 0)
        buy(camp)
        precondition(camp.campRewardsStatus(now: later).horn.isAttracting)
        let before = camp.money
        precondition(camp.depositLumber(10) == 15 && camp.money == before)
        precondition(camp.collect(.lumber) == 15 && camp.money == before + 15)
        print("Retirement tests passed")
    }
}
