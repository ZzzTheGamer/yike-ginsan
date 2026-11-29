import SwiftUI
import AppKit

func clockText(_ seconds: Int) -> String {
    String(format: "%02d:%02d", seconds / 60, seconds % 60)
}

private let companionImage = Bundle.main.url(forResource: "GinsanPet", withExtension: "png")
    .flatMap { NSImage(contentsOf: $0) }

struct FocusCompanionPortrait: View {
    var body: some View {
        if let companionImage {
            Image(nsImage: companionImage)
                .resizable().interpolation(.high).scaledToFit()
                .accessibilityHidden(true)
        }
    }
}

private struct CompanionTimer: View {
    let active: ActiveBlock
    let now: Date

    private var remaining: Int { active.remainingSeconds(at: now) }

    private var progress: Double {
        max(0, min(1, 1 - Double(remaining) / Double(max(1, active.minutes) * 60)))
    }

    private var endLabel: String {
        guard let end = active.endDate else { return "继续后更新" }
        let format = Calendar.current.isDate(now, inSameDayAs: end) ? "HH:mm" : "M/d HH:mm"
        return localDate(end, format)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    colors: [Color(red: 0.87, green: 0.94, blue: 0.97),
                             Color(red: 0.94, green: 0.97, blue: 0.95),
                             Color(red: 1.0, green: 0.97, blue: 0.89)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                ZStack(alignment: .bottom) {
                    Ellipse().fill(Ink.teal.opacity(0.10))
                        .frame(width: 84, height: 8).blur(radius: 2)
                    FocusCompanionPortrait()
                        .padding(.horizontal, 12)
                        .padding(.bottom, 2)
                }
                .padding(.top, 20).padding(.bottom, 9)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(alignment: .center) {
                    Text("银桑陪你专注")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    Spacer()
                    HStack(spacing: 5) {
                        Circle().fill(active.isPaused ? Ink.muted : Ink.teal).frame(width: 5, height: 5)
                        Text(active.isPaused ? "已暂停" : "专注中")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.white.opacity(0.7), in: Capsule())
                }
                .padding(13)
            }
            .frame(height: 180)
            VStack(alignment: .leading, spacing: 5) {
                Label("剩余时间", systemImage: "timer")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.muted)
                Text(clockText(remaining))
                    .font(.system(size: 55, weight: .medium, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.62)
                    .accessibilityLabel("剩余 \(remaining / 60) 分 \(remaining % 60) 秒")
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Ink.line.opacity(0.6))
                        Capsule().fill(Ink.teal)
                            .frame(width: max(progress == 0 ? 0 : 2, geometry.size.width * progress))
                    }
                }
                .frame(height: 3).padding(.top, 2).accessibilityHidden(true)
                HStack {
                    Text("预计结束").foregroundStyle(Ink.muted)
                    Spacer()
                    Text(verbatim: endLabel).monospacedDigit().fontWeight(.semibold)
                }
                .font(.system(size: 12)).padding(.top, 7)
            }
            .padding(.horizontal, 17).padding(.top, 13).padding(.bottom, 15)
            .background(Color(red: 1, green: 0.989, blue: 0.965))
        }
        .foregroundStyle(Ink.ink)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.line.opacity(0.8)))
    }
}

struct FocusPanel: View {
    @ObservedObject var store: BlockStore
    let done: () -> Void
    @State private var confirmStop = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let current = store.active {
                HStack(alignment: .top, spacing: 12) {
                    Text(current.task)
                        .font(.system(size: 20, weight: .bold)).lineLimit(3)
                    Spacer()
                    Button(action: done) { Image(systemName: "xmark.circle.fill").font(.title3) }
                        .buttonStyle(.plain).foregroundStyle(Ink.muted)
                        .accessibilityLabel("返回日历")
                }
                CompanionTimer(active: current, now: store.now)
                HStack(spacing: 8) {
                    Button { current.isPaused ? store.resume() : store.pause() } label: {
                        Label(current.isPaused ? "继续" : "暂停", systemImage: current.isPaused ? "play" : "pause")
                    }.buttonStyle(ActionStyle(prominent: false))
                    Button { store.complete(); done() } label: {
                        Label("完成任务", systemImage: "checkmark")
                    }.buttonStyle(ActionStyle())
                }
                Button("结束计时并保留记录") { confirmStop = true }
                    .buttonStyle(.plain).font(.caption).foregroundStyle(Ink.muted)
            }
        }
        .padding(18).frame(width: 360).foregroundStyle(Ink.ink).background(Ink.card)
        .environment(\.colorScheme, .light)
        .alert("结束这次计时？", isPresented: $confirmStop) {
            Button("继续专注", role: .cancel) {}
            Button("结束计时") { store.finish(); done() }
        } message: { Text("已专注的时长会保存，日历上的任务仍可继续。") }
        .onChange(of: store.active?.id) { newID in if newID == nil { done() } }
    }
}

struct FocusRecord: View {
    let block: FinishedBlock
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(block.task).font(.title2.bold()).lineLimit(5)
            Label(block.completed ? "已完成" : "已结束计时", systemImage: block.completed ? "checkmark.circle" : "stop.circle")
                .foregroundStyle(Ink.teal)
            Text(localDate(block.startedAt, "yyyy年M月d日 HH:mm") + " – " + localDate(block.endedAt, "M月d日 HH:mm"))
            HStack {
                Text(block.checkedOff == true ? "完成方式" : "实际专注")
                Spacer()
                Text(block.checkedOff == true ? "手动勾选" : clockText(block.focusedSeconds)).monospacedDigit()
            }
            if block.completed {
                HStack { Text("获得银币"); Spacer(); Text("+\(rewardCoins(block))") }
            }
            Button("返回日历") { dismiss() }.buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
        }
        .padding(24).frame(width: 360).foregroundStyle(Ink.ink).background(Ink.card)
    }
}
