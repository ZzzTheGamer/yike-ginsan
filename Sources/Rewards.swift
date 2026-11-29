import SwiftUI

func rewardCoins(_ block: FinishedBlock) -> Int {
    guard block.completed else { return 0 }
    return 5 + min(120, max(0, block.focusedSeconds) / 60)
}

private enum RewardColors {
    static let paper = Color(red: 0.992, green: 0.984, blue: 0.959)
    static let ink = Color(red: 20 / 255, green: 32 / 255, blue: 45 / 255)
    static let teal = Color(red: 20 / 255, green: 109 / 255, blue: 118 / 255)
    static let sky = Color(red: 0.875, green: 0.937, blue: 0.958)
    static let silver = Color(red: 0.79, green: 0.85, blue: 0.87)
    static let quiet = Color(red: 0.28, green: 0.35, blue: 0.39)
}

enum RewardPrize: String, CaseIterable, Identifiable {
    case strawberryMilk, parfait, signboard
    var id: String { rawValue }

    var title: String {
        switch self {
        case .strawberryMilk: return "草莓牛奶"
        case .parfait: return "宇治银时芭菲"
        case .signboard: return "万事屋招牌"
        }
    }

    var description: String {
        switch self {
        case .strawberryMilk: return "冰箱里留给你的那一盒。"
        case .parfait: return "给今天的努力加一勺甜。"
        case .signboard: return "把万事屋的小招牌带回家。"
        }
    }

    var price: Int {
        switch self {
        case .strawberryMilk: return 10
        case .parfait: return 35
        case .signboard: return 80
        }
    }

    var tint: Color {
        switch self {
        case .strawberryMilk: return Color(red: 0.98, green: 0.90, blue: 0.89)
        case .parfait: return Color(red: 0.81, green: 0.9, blue: 0.87)
        case .signboard: return Color(red: 0.96, green: 0.90, blue: 0.77)
        }
    }
}

@MainActor
final class RewardWallet: ObservableObject {
    private let defaults: UserDefaults
    private let ledgerKey = "rewardShop.redemptions.v1"
    @Published private var redemptions: [String: Int]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        redemptions = defaults.dictionary(forKey: ledgerKey) as? [String: Int] ?? [:]
    }

    func balance(history: [FinishedBlock]) -> Int {
        let earned = history.reduce(0) { $0 + rewardCoins($1) }
        let spent = redemptions.values.reduce(0, +)
        return max(0, earned - spent)
    }

    func owns(_ prize: RewardPrize) -> Bool {
        redemptions[prize.id] != nil
    }

    func redeem(_ prize: RewardPrize, history: [FinishedBlock]) {
        let stored = defaults.dictionary(forKey: ledgerKey) as? [String: Int] ?? [:]
        if redemptions != stored { redemptions = stored }
        guard !owns(prize), balance(history: history) >= prize.price else { return }
        var updated = redemptions
        updated[prize.id] = prize.price
        defaults.set(updated, forKey: ledgerKey)
        redemptions = updated
    }
}

private struct KeepsakeCard: ViewModifier {
    var fill: Color
    var radius: CGFloat = 8

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(RewardColors.ink.opacity(0.14), lineWidth: 1))
    }
}

private struct CoinMark: View {
    var body: some View {
        ZStack {
            Circle().fill(RewardColors.silver).overlay(Circle().strokeBorder(RewardColors.ink, lineWidth: 1.8))
            Circle().inset(by: 3).stroke(RewardColors.ink.opacity(0.6), lineWidth: 0.8)
            Rectangle().fill(RewardColors.ink).frame(width: 5, height: 5).rotationEffect(.degrees(45))
        }
        .frame(width: 21, height: 21)
        .accessibilityHidden(true)
    }
}

// Each collectible is drawn on the same 80-by-70 card so it also reads at icon size.
private struct PrizeArt: View {
    let prize: RewardPrize

    var body: some View {
        Canvas { original, size in
            var context = original
            let scale = min(size.width / 80, size.height / 70)
            context.translateBy(x: (size.width - 80 * scale) / 2, y: (size.height - 70 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let ink = RewardColors.ink

            func polygon(_ points: [CGPoint], color: Color, border: CGFloat = 2) {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                context.fill(path, with: .color(color))
                context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: border, lineJoin: .round))
            }

            func ellipse(_ rect: CGRect, color: Color, border: CGFloat = 1.7) {
                let path = Path(ellipseIn: rect)
                context.fill(path, with: .color(color))
                context.stroke(path, with: .color(ink), lineWidth: border)
            }

            func line(_ points: [CGPoint], color: Color = RewardColors.ink, width: CGFloat = 1.8) {
                var path = Path()
                path.addLines(points)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }

            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
            switch prize {
            case .strawberryMilk:
                let cream = RewardColors.paper
                polygon([point(21, 23), point(43, 27), point(43, 60), point(21, 55)], color: cream)
                polygon([point(43, 27), point(58, 22), point(58, 54), point(43, 60)], color: Color(red: 0.84, green: 0.69, blue: 0.72))
                polygon([point(21, 23), point(27, 13), point(48, 17), point(43, 27)], color: .white)
                polygon([point(43, 27), point(48, 17), point(52, 14), point(58, 22)], color: RewardColors.teal)
                polygon([point(27, 13), point(27, 9), point(52, 12), point(52, 16), point(48, 17)], color: cream)
                polygon([point(26, 39), point(30, 36), point(35, 37), point(38, 40), point(35, 45), point(32, 48), point(27, 44)], color: Color(red: 0.71, green: 0.44, blue: 0.49), border: 1.3)
                line([point(30, 34), point(32, 38), point(35, 35)], width: 1.4)
                line([point(46, 33), point(54, 30)], width: 1.2)
                line([point(46, 37), point(54, 34)], width: 1.2)
                line([point(33, 40), point(33, 41)], color: cream, width: 1)
            case .parfait:
                polygon([point(48, 30), point(57, 6), point(61, 8), point(51, 32)], color: Color(red: 0.77, green: 0.73, blue: 0.62))
                line([point(56, 10), point(59, 13)], width: 1.3)
                line([point(53, 16), point(57, 19)], width: 1.3)
                ellipse(CGRect(x: 23, y: 19, width: 21, height: 20), color: Color(red: 0.55, green: 0.71, blue: 0.42))
                ellipse(CGRect(x: 34, y: 17, width: 20, height: 23), color: RewardColors.paper)
                ellipse(CGRect(x: 39, y: 12, width: 8, height: 8), color: RewardColors.teal)
                line([point(43, 13), point(46, 8), point(49, 7)], width: 1.5)
                polygon([point(21, 31), point(58, 31), point(44, 49), point(36, 49)], color: .white)
                polygon([point(25, 35), point(53, 35), point(46, 44), point(33, 44)], color: Color(red: 0.64, green: 0.76, blue: 0.48), border: 1.2)
                polygon([point(38, 49), point(42, 49), point(42, 57), point(49, 59), point(49, 61), point(30, 61), point(30, 59), point(38, 57)], color: .white)
            case .signboard:
                line([point(19, 27), point(40, 9), point(63, 24)], width: 2.2)
                ellipse(CGRect(x: 38, y: 7, width: 4.5, height: 4.5), color: RewardColors.paper)
                polygon([point(9, 28), point(68, 22), point(70, 46), point(11, 52)], color: Color(red: 0.75, green: 0.61, blue: 0.42))
                polygon([point(12, 30), point(65, 25), point(66, 43), point(14, 48)], color: RewardColors.paper, border: 1.2)
                var words = context
                words.translateBy(x: 39, y: 36)
                words.rotate(by: .degrees(-5))
                words.draw(Text(verbatim: "万事屋").font(.system(size: 13, weight: .heavy)).foregroundColor(ink), at: .zero)
            }
        }
        .frame(width: 80, height: 64)
        .background(RoundedRectangle(cornerRadius: 4).fill(prize.tint))
        .accessibilityHidden(true)
    }
}

private struct CloseRewardSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                .frame(width: 28, height: 28)
                .background(Circle().fill(RewardColors.ink.opacity(0.055)))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("关闭")
    }
}

struct RewardShop: View {
    let history: [FinishedBlock]
    @ObservedObject var wallet: RewardWallet

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("万事屋奖品铺").font(.system(size: 29, weight: .bold, design: .rounded))
                    Text("完成任务攒下的银币，可以换这里的小物。")
                        .foregroundStyle(RewardColors.quiet).font(.system(size: 13))
                }
                Spacer()
                CloseRewardSheet()
            }
            HStack(spacing: 9) {
                CoinMark()
                Text("持有银币").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(verbatim: "\(wallet.balance(history: history))")
                    .font(.system(size: 23, weight: .black, design: .rounded)).monospacedDigit()
            }
            .padding(.horizontal, 15).frame(height: 46)
            .modifier(KeepsakeCard(fill: RewardColors.sky, radius: 9))
            VStack(spacing: 10) {
                ForEach(RewardPrize.allCases) { prize in
                    prizeRow(prize)
                }
            }
        }
        .foregroundStyle(RewardColors.ink)
        .padding(26)
        .frame(width: 510)
        .background(RewardColors.paper)
        .environment(\.colorScheme, .light)
    }

    private func prizeRow(_ prize: RewardPrize) -> some View {
        let owns = wallet.owns(prize)
        let balance = wallet.balance(history: history)
        return HStack(spacing: 12) {
            PrizeArt(prize: prize)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: prize.title).font(.system(size: 18, weight: .heavy))
                Text(verbatim: prize.description).font(.system(size: 11)).foregroundStyle(RewardColors.quiet)
                Text("\(prize.price) 银币").font(.system(size: 11, weight: .bold))
            }
            Spacer(minLength: 2)
            Button {
                wallet.redeem(prize, history: history)
            } label: {
                Group {
                    if owns {
                        Label("已收藏", systemImage: "checkmark")
                    } else if balance < prize.price {
                        Text("还差 \(prize.price - balance) 币")
                    } else {
                        Text("兑换")
                    }
                }
                .font(.system(size: 12, weight: .bold))
                .frame(minWidth: 69, minHeight: 30)
                .foregroundStyle(owns || balance < prize.price ? RewardColors.ink : Color.white)
                .background(RoundedRectangle(cornerRadius: 4).fill(owns ? prize.tint : balance < prize.price ? RewardColors.paper : RewardColors.ink))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(RewardColors.ink.opacity(owns || balance >= prize.price ? 1 : 0.25), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(owns || balance < prize.price)
            .accessibilityLabel(owns ? "\(prize.title)，已收藏" : "兑换\(prize.title)，\(prize.price)银币")
        }
        .padding(9)
        .modifier(KeepsakeCard(fill: .white, radius: 9))
    }
}

struct CompletionReward: View {
    let block: FinishedBlock
    @Environment(\.dismiss) private var dismiss

    private var encouragement: String {
        let lines = ["这件事划掉啦。冰箱里还有草莓牛奶。", "银桑替你看了看清单，可以歇一会儿了。", "又办妥一件。伸个懒腰，再过你的好日子。", "今天的万事屋账本上，多了你认真做完的一件事。"]
        return lines[Int(block.id.uuid.0) % lines.count]
    }

    private var focusedTime: String {
        let seconds = max(0, block.focusedSeconds)
        if seconds < 60 { return "\(seconds) 秒" }
        if seconds.isMultiple(of: 60) { return "\(seconds / 60) 分钟" }
        return "\(seconds / 60) 分 \(seconds % 60) 秒"
    }

    private var taskTitle: some View {
        Text(verbatim: block.task)
            .font(.system(size: 18, weight: .heavy))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("万事屋 · 委托回执").font(.system(size: 13, weight: .bold))
                Spacer()
                CloseRewardSheet()
            }
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("委托完成")
                        .font(.system(size: 31, weight: .bold, design: .rounded))
                    HStack(spacing: 7) {
                        CoinMark()
                        Text("+\(rewardCoins(block)) 银币")
                            .font(.system(size: 19, weight: .semibold, design: .rounded))
                            .foregroundStyle(RewardColors.teal)
                    }
                }
                Spacer()
                FocusCompanionPortrait()
                    .frame(width: 100, height: 96)
            }
            .padding(.leading, 20).padding(.trailing, 13).padding(.vertical, 7)
            .modifier(KeepsakeCard(fill: RewardColors.sky, radius: 12))
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("本次委托").foregroundStyle(RewardColors.quiet).font(.system(size: 12, weight: .semibold))
                    ViewThatFits(in: .vertical) {
                        taskTitle
                        ScrollView { taskTitle }
                    }
                    .frame(height: 49, alignment: .topLeading)
                }
                Spacer(minLength: 18)
                VStack(alignment: .trailing, spacing: 6) {
                    Text(block.checkedOff == true ? "完成方式" : "实际专注").foregroundStyle(RewardColors.quiet).font(.system(size: 12, weight: .semibold))
                    Text(verbatim: block.checkedOff == true ? "手动勾选" : focusedTime).font(.system(size: 17, weight: .heavy, design: .rounded))
                }
                .fixedSize()
            }
            Divider().overlay(RewardColors.ink.opacity(0.12))
            Text(verbatim: encouragement).font(.system(size: 14, weight: .medium))
            Button { dismiss() } label: {
                Text("回到日历").font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 42)
                    .modifier(KeepsakeCard(fill: RewardColors.teal, radius: 5))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
        .padding(25)
        .frame(width: 476)
        .foregroundStyle(RewardColors.ink)
        .background(RewardColors.paper)
        .environment(\.colorScheme, .light)
    }
}
