import Foundation

@main
struct CampRewardsTests {
    static let start = Calendar.current.date(from: DateComponents(
        year: 2030, month: 3, day: 1, hour: 9
    ))!
    static let fullPack = CampInventory(planks: 8, meat: 0, larder: 3, oven: 0,
                                        counter: 0, fish: 0, health: 10)

    static func main() {
        firstCamp()
        legacyAndAwayIncome()
        hornRewards()
        freeHornCalls()
        offlineCurves()
        legacyHornAndBrassMarks()
        trialAndExpedition()
        print("Camp rewards tests passed")
    }

    static func firstCamp() {
        withIsolatedSave { defaults in
            var camp = Economy(defaults: defaults, now: start)
            check(camp.campRewardsStatus(now: start).sledReadyAt == nil, "A new camp has no sled")
            buy(camp, now: start)
            check(camp.campRewardsStatus(now: start).sledReadyAt == start.addingTimeInterval(1_200),
                  "Lighting the fire starts the one-time trip")
            check(!camp.campRewardsStatus(now: start).horn.isUnlocked &&
                  !camp.reserveHornReward(token: "early", now: start), "The horn waits for the hunt gate")
            check(camp.claimSled(now: start.addingTimeInterval(1_199)) == 0, "No early sled cash")
            buy(camp, now: start)
            let ordinary = camp.recordChiefHuntWin(cash: 6, inventory: fullPack, now: start)
            check(ordinary.bonusCash == 0 && ordinary.inventory == fullPack, "Ordinary hunt is unchanged")
            check(!camp.campRewardsStatus(now: start).horn.isUnlocked, "The horn waits for a stove")
            buy(camp, now: start)
            check(camp.campRewardsStatus(now: start).horn.isUnlocked, "Cookhouse plus a won hunt unlocks the horn")
            check(camp.campRewardsStatus(now: start).horn.freeCallAvailable, "The first call is free")
            buy(camp, now: start)
            check(camp.campRewardsStatus(now: start).orenHired, "Hire is available without rescue")
            for _ in 0..<4 { camp.recordCampMealServed(cash: 10, inventory: fullPack, now: start) }

            let returnTime = start.addingTimeInterval(1_200)
            camp = Economy(defaults: defaults, now: returnTime)
            let ready = camp.campRewardsStatus(now: returnTime)
            check(ready.sledIsReady && ready.orenMealsServed == 3 && ready.orenHuntCompleted,
                  "The sled and previously completed objectives survive relaunch")
            check(!ready.orenSignEarned, "Reading the sled is part of the rescue")
            let beforeReward = camp.money
            check(camp.claimSled(now: returnTime) == 12, "Redeeming the sled credits $12")
            camp = Economy(defaults: defaults, now: returnTime)
            check(camp.claimSled(now: returnTime) == 0 && camp.money == beforeReward + 12,
                  "The sled pays exactly once across relaunch")
            check(camp.campRewardsStatus(now: returnTime).orenSignEarned, "The route earns the sign")
        }
        withIsolatedSave { defaults in
            let camp = Economy(defaults: defaults, now: start)
            for _ in 0..<3 { buy(camp, now: start) }
            check(!camp.campRewardsStatus(now: start).horn.isUnlocked &&
                  !camp.reserveHornReward(token: "early", now: start), "A cookhouse alone does not unlock the horn")
            camp.recordChiefHuntWin(cash: 6, inventory: fullPack, now: start)
            check(camp.reserveHornReward(token: "first", now: start), "One hunt after the cookhouse unlocks it")
        }
    }

    static func legacyAndAwayIncome() {
        withIsolatedSave { defaults in
            defaults.set(4, forKey: "arcade.step")
            defaults.set(7, forKey: "arcade.money")
            defaults.set(18, forKey: "arcade.padPaid")
            defaults.set(start, forKey: "arcade.lastActive")
            defaults.set(try! JSONEncoder().encode(fullPack), forKey: "arcade.inventory.v1")
            let returnTime = start.addingTimeInterval(12 * 3_600)
            var camp = Economy(defaults: defaults, now: returnTime)
            let status = camp.campRewardsStatus(now: returnTime)
            check(status.horn.isUnlocked && !status.orenHuntCompleted, "Legacy horn access preserves route requirements")
            check(status.sledIsReady && status.offlineCapHours == 8 && status.offlineRatePerMinute == 0.7,
                  "Old saves honor the time already away and existing mill rate")
            check(camp.campInventory == fullPack && camp.money == 7 && camp.paidIntoCurrentPad == 18,
                  "Preserve the existing inventory, cash and pad payment")
            check(camp.claimOfflineLumberCash(now: returnTime) == 336, "The 12-hour claim is capped at eight hours")

            camp = Economy(defaults: defaults, now: returnTime)
            check(camp.money == 343 && camp.claimOfflineLumberCash(now: returnTime) == 0,
                  "The offline credit cannot be duplicated after reload")
            check(camp.currentStep?.price == 220 && camp.paidIntoCurrentPad == 18,
                  "Receipt leaves expansion and existing partial payment available")
            let receipt = camp.campRewardsStatus(now: returnTime).offlineReceipt!
            check(receipt.cash == 336, "The receipt remains unread after reload")
            let later = returnTime.addingTimeInterval(3_600)
            check(camp.claimOfflineLumberCash(now: later) == 42, "A subsequent absence credits only its own time")
            let latest = camp.campRewardsStatus(now: later).offlineReceipt!
            check(latest.cash == 378 && latest.id != receipt.id, "Unread earnings accumulate under a new receipt")
            camp.acknowledgeOfflineReceipt(id: receipt.id)
            check(camp.campRewardsStatus(now: later).offlineReceipt == latest, "An old receipt cannot clear new credit")
            camp.acknowledgeOfflineReceipt(id: latest.id)
            camp = Economy(defaults: defaults, now: later)
            check(camp.campRewardsStatus(now: later).offlineReceipt == nil && camp.money == 385,
                  "Acknowledgment survives relaunch and preserves the credited cash")
        }
    }

    static func hornRewards() {
        withIsolatedSave { defaults in
            defaults.set(4, forKey: "arcade.step")
            var camp = Economy(defaults: defaults, now: start)
            check(!camp.earnHornReward(token: "first", now: start), "No grant without an ad reservation")
            check(camp.reserveHornReward(token: "skip", now: start), "First call requires an ad")
            check(!camp.reserveHornReward(token: "second", now: start) &&
                  !camp.claimBrassMarks(now: start), "No overlapping reservation or paid bypass")
            camp.cancelHornReward(token: "skip")
            check(!camp.earnHornReward(token: "skip", now: start) &&
                  camp.campRewardsStatus(now: start).horn.marksRemaining == 0, "Skip grants nothing")
            check(camp.reserveHornReward(token: "first", now: start), "Reserve the first call")
            check(!camp.earnHornReward(token: "wrong", now: start), "Ignore unrelated callbacks")
            check(camp.earnHornReward(token: "first", now: start), "Reward the first completion")
            check(camp.campRewardsStatus(now: start).horn.marksRemaining == 1, "One ad adds one hunt")
            check(camp.reserveHornReward(token: "stack", now: start) &&
                  camp.earnHornReward(token: "stack", now: start), "Calls stack")
            let perfect = camp.recordChiefHuntWin(cash: 12, inventory: fullPack, now: start)
            check(perfect.bonusCash == 6 && perfect.bonusMeat == 1 && perfect.inventory.larder == 4,
                  "Perfect dodge pays once and the marked meat bypasses a full pack")
            check(perfect.inventory.planks == 8 && camp.money == 18, "Preserve the full pack and ordinary cash")

            camp = Economy(defaults: defaults, now: start)
            let active = camp.campRewardsStatus(now: start).horn
            check(active.marksRemaining == 1 && active.lockedBounty == 6 && active.activationID == "first" &&
                  active.isAttracting,
                  "Locked bounty and remaining marks reload")
            check(camp.campInventory == perfect.inventory && camp.money == 18,
                  "Inventory, credit and marks recover together")
            finishMarks(camp, count: 1, at: start)
            let cooled = start
            check(camp.reserveHornReward(token: "declined", now: cooled), "Offer immediately available")
            camp.cancelHornReward(token: "declined")
            check(!camp.earnHornReward(token: "declined", now: cooled), "Decline grants nothing")
            check(camp.reserveHornReward(token: "abandoned", now: cooled), "An unused offer reserves availability")
            camp = Economy(defaults: defaults, now: cooled)
            check(camp.reserveHornReward(token: "earned1", now: cooled), "Relaunch recovers an unfinished offer")
            check(camp.earnHornReward(token: "earned1", now: cooled), "An earned callback grants the call")
            camp.cancelHornReward(token: "earned1")
            check(!camp.earnHornReward(token: "earned1", now: cooled),
                  "Duplicate callback and late dismissal cannot change an earned call")
            camp = Economy(defaults: defaults, now: cooled)
            let rewarded = camp.campRewardsStatus(now: cooled).horn
            check(rewarded.isAttracting && rewarded.marksRemaining == 1,
                  "Earned call survive a restart")
            finishMarks(camp, count: 1, at: cooled)

            let beforeMidnight = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: start)!
            let tomorrow = beforeMidnight.addingTimeInterval(1)
            check(camp.reserveHornReward(token: "earned2", now: beforeMidnight), "Call before midnight")
            check(camp.earnHornReward(token: "earned2", now: tomorrow),
                  "Honor the earned callback after midnight")
            let refreshed = camp.campRewardsStatus(now: tomorrow).horn
            check(refreshed.isAttracting && refreshed.marksRemaining == 1,
                  "The next day keeps the earned call")

            let laterDay = tomorrow.addingTimeInterval(3 * 86_400)
            camp = Economy(defaults: defaults, now: laterDay)
            check(camp.campRewardsStatus(now: laterDay).horn.marksRemaining == 1, "Marks never expire")
            finishMarks(camp, count: 1, at: laterDay)
            check(!camp.reserveHornReward(token: "first", now: laterDay), "Never reuse an earned token")
            for n in 1...8 {
                let token = "next-ad-\(n)"
                check(camp.reserveHornReward(token: token, now: laterDay), "No daily cap")
                check(camp.earnHornReward(token: token, now: laterDay), "Grant one hunt")
                check(!camp.earnHornReward(token: token, now: laterDay), "Ignore duplicates")
                camp = Economy(defaults: defaults, now: laterDay)
                check(camp.campRewardsStatus(now: laterDay).horn.marksRemaining == n, "Balance survives restart")
            }
            finishMarks(camp, count: 8, at: laterDay)
            check(!camp.campRewardsStatus(now: laterDay).horn.isAttracting, "Final mark ends attraction")
        }
    }

    static func offlineCurves() {
        let cap = 480.0
        check(Economy.offlinePaidMinutes(120, frontLoaded: false) == 120 &&
              Economy.offlinePaidMinutes(cap, frontLoaded: false) == cap, "The linear mill pays by the minute")
        check(Economy.offlinePaidMinutes(120, frontLoaded: true) == 240, "The front-loaded mill pays double for two hours")
        check(abs(Economy.offlinePaidMinutes(cap, frontLoaded: true) - cap) < 0.001, "Both curves pay the same full shift")
        var last = -1.0
        for m in stride(from: 0.0, through: cap, by: 15) {
            let paid = Economy.offlinePaidMinutes(m, frontLoaded: true)
            check(paid > last, "Front-loaded pay keeps rising")
            last = paid
            for front in [false, true] {
                let p = Economy.offlinePaidMinutes(m, frontLoaded: front)
                let back = Economy.offlineAwayMinutes(forPaidMinutes: p, frontLoaded: front) ?? -1
                check(abs(back - m) < 0.001, "Away minutes invert the curve at \(m)")
            }
        }
        check(Economy.offlineAwayMinutes(forPaidMinutes: cap + 1, frontLoaded: false) == nil, "Nothing past a full shift")
        withIsolatedSave { defaults in
            defaults.set(4, forKey: "arcade.step")
            let camp = Economy(defaults: defaults, now: start)
            let need = camp.nextBuildShortfall ?? -1
            check(need >= 0 && need <= 220, "The camp expansion is the next build")
            let minutes = camp.awayMinutes(toEarn: need) ?? -1
            check(minutes > 0 && abs(Double(need) / minutes - Double(camp.fullShiftEarnings) / cap) < 0.01,
                  "The forecast matches the mill's pay rate")
        }
    }

    static func freeHornCalls() {
        withIsolatedSave { defaults in
            defaults.set(4, forKey: "arcade.step")
            var camp = Economy(defaults: defaults, now: start)
            check(camp.campRewardsStatus(now: start).horn.freeCallAvailable, "A camp past the hire gets a free call")
            check(camp.reserveHornReward(token: "pending", now: start) && !camp.claimFreeHornCall(now: start),
                  "No free call while an ad is pending")
            check(camp.earnHornReward(token: "pending", now: start), "The pending ad still pays")
            check(camp.claimFreeHornCall(now: start), "Claim the free call")
            let horn = camp.campRewardsStatus(now: start).horn
            check(horn.marksRemaining == 2 && horn.isAttracting && !horn.freeCallAvailable,
                  "A free call adds one attracting hunt and banks the ad hunt")
            camp = Economy(defaults: defaults, now: start)
            check(!camp.claimFreeHornCall(now: start.addingTimeInterval(3_600)), "One free call per day across relaunch")
            let tomorrow = start.addingTimeInterval(86_400)
            check(camp.campRewardsStatus(now: tomorrow).horn.freeCallAvailable && camp.claimFreeHornCall(now: tomorrow),
                  "A new day refreshes the free call")
            check(camp.campRewardsStatus(now: tomorrow).horn.marksRemaining == 3, "Free marks stack and never expire")
        }
        withIsolatedSave { defaults in
            let camp = Economy(defaults: defaults, now: start)
            for _ in 0..<2 { buy(camp, now: start) }
            check(!camp.claimFreeHornCall(now: start), "No free call before the horn unlocks")
        }
    }

    static func legacyHornAndBrassMarks() {
        withIsolatedSave { defaults in
            defaults.set(4, forKey: "arcade.step")
            var camp = Economy(defaults: defaults, now: start)
            check(camp.reserveHornReward(token: "old", now: start) &&
                  camp.earnHornReward(token: "old", now: start), "Seed saved marks")
            let key = "arcade.camp.v1"
            var snapshot = try! JSONSerialization.jsonObject(with: defaults.data(forKey: key)!) as! [String: Any]
            var rewards = snapshot["rewards"] as! [String: Any]
            var marks = rewards["markedHunts"] as! [String: Any]
            marks.removeValue(forKey: "attractsBears")
            marks["marksRemaining"] = 3
            rewards["markedHunts"] = marks
            rewards.removeValue(forKey: "brassBonusesUsed")
            rewards["legacyHornEligible"] = true
            rewards["hasUsedExtraCall"] = true
            rewards["freeHornUsed"] = true
            rewards["extraHornCallsUsed"] = 1
            snapshot["rewards"] = rewards
            defaults.set(try! JSONSerialization.data(withJSONObject: snapshot), forKey: key)
            camp = Economy(defaults: defaults, now: start)
            let old = camp.campRewardsStatus(now: start).horn
            check(old.marksRemaining == 3 && !old.isAttracting,
                  "Legacy marks pay without drawing bears")
            finishMarks(camp, count: 3, at: start)
            var now = start
            for remaining in [1, 0] {
                now = now.addingTimeInterval(90)
                check(camp.claimBrassMarks(now: now), "Grant only the legacy bonus")
                camp = Economy(defaults: defaults, now: now)
                let brass = camp.campRewardsStatus(now: now).horn
                check(!brass.isAttracting && brass.marksRemaining == 3 && brass.brassMarksRemaining == remaining,
                      "Brass marks do not call bears or consume a rewarded ad")
                finishMarks(camp, count: 3, at: now)
            }
            now = now.addingTimeInterval(90)
            check(!camp.claimBrassMarks(now: now) && camp.reserveHornReward(token: "last", now: now),
                  "Two sets of Brass marks leave ads available")
        }
    }

    static func trialAndExpedition() {
        withIsolatedSave { defaults in
            var camp = Economy(defaults: defaults, now: start)
            for _ in 0..<3 { buy(camp, now: start) }
            _ = camp.recordChiefHuntWin(cash: 6, inventory: fullPack, now: start)
            check(camp.reserveHornReward(token: "locked-bounty", now: start) &&
                  camp.earnHornReward(token: "locked-bounty", now: start), "Activate before any hunt upgrade")
            check(camp.reserveHornReward(token: "second", now: start) &&
                  camp.earnHornReward(token: "second", now: start), "Save another mark for after the expedition")
            for _ in 0..<60 {
                if camp.frontierTrialActive { break }
                buy(camp, now: start)
            }
            check(camp.frontierTrialActive && camp.bearBounty > 6, "Reach trial after improving the ordinary bounty")
            for _ in 1..<camp.frontierTrialProgress.bearTarget { camp.recordTrialBearHunt() }
            for _ in 0..<camp.frontierTrialProgress.mealTarget { camp.recordTrialMealServed() }
            for _ in 0..<camp.frontierTrialProgress.lumberTarget { camp.recordTrialLumberShipment() }
            let before = camp.money
            let won = camp.recordChiefHuntWin(cash: camp.bearBounty, inventory: fullPack, now: start)
            check(won.bonusCash == 6, "A hunt upgrade does not change the active call's bounty")
            camp = Economy(defaults: defaults, now: start)
            check(camp.frontierTrialProgress.isReady && camp.trialBearHunts == camp.frontierTrialProgress.bearTarget,
                  "A successful marked hunt counts once and can complete the trial")
            check(camp.money == before + camp.bearBounty + 6 && camp.campInventory == won.inventory,
                  "The last trial hunt's cash and food recover with the objective")
            buy(camp, now: start)
            check(camp.trialBearHunts == 0, "Advancing the chapter resets the trial")
            check(camp.enterUnlockedExpedition() != nil, "A completed trial opens the expedition")
            let marks = camp.campRewardsStatus(now: start).horn.marksRemaining
            let southern = camp.recordChiefHuntWin(cash: 10, inventory: fullPack, now: start)
            check(southern.bonusCash == 0 && southern.marksRemaining == marks && marks == 1,
                  "Chapter changes preserve marks and expedition wins never spend them")
            camp.returnToCampFromExpedition()
            let resumed = camp.recordChiefHuntWin(cash: camp.bearBounty, inventory: fullPack, now: start)
            check(resumed.bonusCash == 6 && resumed.marksRemaining == 0, "The next north-clearing win spends a mark")
        }
    }

    static func finishMarks(_ camp: Economy, count: Int, at date: Date) {
        for _ in 0..<count {
            let reward = camp.recordChiefHuntWin(cash: 6, inventory: camp.campInventory ?? fullPack, now: date)
            check(reward.bonusCash == 6 && reward.bonusMeat == 1, "Every mark has one bonus payout")
        }
    }

    static func buy(_ camp: Economy, now: Date) {
        let price = camp.currentStep!.price - camp.paidIntoCurrentPad
        camp.earn(price)
        check(camp.drainTowardPad(chunk: price) == price, "Fund the next camp build")
        camp.completeCurrentPad(now: now)
    }

    static func withIsolatedSave(_ run: (UserDefaults) -> Void) {
        let suite = "frostwood.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        run(defaults)
    }

    static func check(_ passed: @autoclosure () -> Bool, _ message: String) {
        precondition(passed(), message)
    }
}
