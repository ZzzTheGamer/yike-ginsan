import Foundation

@main
struct RewardsCheck {
    @MainActor static func main() throws {
        let name = "local.yike.reward-check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let wallet = RewardWallet(defaults: defaults)
        func record(_ seconds: Int, completed: Bool = true) -> FinishedBlock {
            FinishedBlock(id: UUID(), task: "完成期末报告的初稿", minutes: 30,
                          startedAt: Date(timeIntervalSince1970: 0),
                          endedAt: Date(timeIntervalSince1970: Double(seconds)),
                          focusedSeconds: seconds, completed: completed)
        }
        let finished = record(781)
        let history = [finished, record(8000), record(59), record(180, completed: false)]
        precondition(rewardCoins(finished) == 18 && rewardCoins(history[1]) == 125)
        precondition(rewardCoins(history[2]) == 5 && rewardCoins(history[3]) == 0)
        wallet.redeem(.strawberryMilk, history: [])
        precondition(!wallet.owns(.strawberryMilk))
        let otherView = RewardWallet(defaults: defaults)
        wallet.redeem(.strawberryMilk, history: history)
        wallet.redeem(.strawberryMilk, history: history)
        otherView.redeem(.strawberryMilk, history: history)
        precondition(wallet.balance(history: history) == 138)
        precondition(otherView.balance(history: history) == 138)
        let restored = RewardWallet(defaults: defaults)
        precondition(restored.owns(.strawberryMilk) && restored.balance(history: history) == 138)
        restored.redeem(.signboard, history: history)
        precondition(restored.balance(history: history) == 58)
        print("Reward accrual, cap, incomplete block, affordability, duplicate redemption, and persistence checks passed.")
    }

}
