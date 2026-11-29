import SwiftUI
import AppKit

private enum CalendarPanel: Identifiable {
    case create(Date, Int), edit(PlannedBlock), record(FinishedBlock), reward(FinishedBlock), shop, focus
    var id: String {
        switch self {
        case .create(let date, _): return "create-\(date.timeIntervalSinceReferenceDate)"
        case .edit(let plan): return "edit-\(plan.id)"
        case .record(let item): return "record-\(item.id)"
        case .reward(let item): return "reward-\(item.id)"
        case .shop: return "shop"
        case .focus: return "focus"
        }
    }
}

private func monday(containing date: Date) -> Date {
    let calendar = Calendar.autoupdatingCurrent
    let day = calendar.startOfDay(for: date)
    let offset = (calendar.component(.weekday, from: day) + 5) % 7
    return calendar.date(byAdding: .day, value: -offset, to: day) ?? day
}

struct BoardView: View {
    @ObservedObject var store: BlockStore
    @ObservedObject var plans: PlanStore
    @ObservedObject var wallet: RewardWallet
    @ObservedObject var pet: DesktopPet

    @State private var weekStart = monday(containing: Date())
    @State private var selection: Date?
    @State private var panel: CalendarPanel?
    @State private var focusAfterDismiss = false
    @State private var showJump = false
    @State private var jumpDate = Date()
    @State private var message: String?

    private let calendar = Calendar.autoupdatingCurrent
    private var monthTitle: String {
        let last = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        let firstTitle = localDate(weekStart, "yyyy年M月")
        if calendar.isDate(last, equalTo: weekStart, toGranularity: .month) { return firstTitle }
        let endFormat = calendar.isDate(last, equalTo: weekStart, toGranularity: .year) ? "M月" : "yyyy年M月"
        return firstTitle + " – " + localDate(last, endFormat)
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            WeekGrid(weekStart: weekStart, plans: plans.plans,
                     history: store.history.filter { $0.planID == nil },
                     selection: selection, onCreate: newBlock,
                     onOpen: { panel = .edit($0) }, onHistory: { panel = .record($0) },
                     onMove: move)
            Divider()
            HStack(spacing: 7) {
                Image(systemName: "cursorarrow").font(.system(size: 11))
                Text("在空白处拖选时间段，点已有时间块可修改。")
                Spacer()
                if let active = store.active {
                    Button { panel = .focus } label: {
                        Label((active.isPaused ? "已暂停  " : "计时中  ") + clockText(active.remainingSeconds(at: store.now)),
                              systemImage: active.isPaused ? "pause.circle" : "timer")
                            .monospacedDigit().fontWeight(.semibold)
                    }.buttonStyle(.plain).foregroundStyle(Ink.teal).help("打开专注计时")
                }
            }
            .font(.system(size: 11)).foregroundStyle(Ink.muted)
            .padding(.horizontal, 17).frame(height: 28).background(Ink.card)
        }
        .foregroundStyle(Ink.ink).background(Ink.card.ignoresSafeArea())
        .ignoresSafeArea(.container, edges: .top)
        .onAppear { synchronizeCompletions(); showPending() }
        .onChange(of: store.lastCompletion?.id) { _ in
            synchronizeCompletions()
            showPending()
        }
        .sheet(item: $panel, onDismiss: { showPending() }) { item in
            switch item {
            case .create(let date, let minutes):
                editor(nil, start: date, minutes: minutes)
            case .edit(let plan):
                editor(plan, start: plan.startsAt, minutes: plan.minutes)
            case .focus: FocusPanel(store: store) { panel = nil }
            case .shop: RewardShop(history: store.history, wallet: wallet)
            case .reward(let block): CompletionReward(block: block)
            case .record(let block): FocusRecord(block: block)
            }
        }
        .alert("日历提醒", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("知道了") { message = nil }
        } message: { Text(message ?? "") }
    }

    private var toolbar: some View {
        HStack(spacing: 11) {
            Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high)
                .frame(width: 29, height: 29).accessibilityHidden(true)
            Button {
                jumpDate = selection ?? weekStart
                showJump.toggle()
            } label: {
                HStack(spacing: 5) {
                    Text(monthTitle).font(.system(size: 20, weight: .semibold))
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Ink.muted)
                }
            }.buttonStyle(.plain).help("跳转到日期")
                .popover(isPresented: $showJump) {
                    VStack(alignment: .trailing, spacing: 10) {
                        DatePicker("选择日期", selection: $jumpDate, displayedComponents: .date)
                            .datePickerStyle(.graphical).labelsHidden()
                        Button("前往这一周") {
                            weekStart = monday(containing: jumpDate)
                            selection = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: jumpDate)
                            showJump = false
                        }.keyboardShortcut(.defaultAction)
                    }.padding(14)
                }
            HStack(spacing: 0) {
                arrow("chevron.left", "上一周") { shift(-7) }
                Button("今天") {
                    weekStart = monday(containing: Date())
                    selection = Date()
                }.buttonStyle(.plain).font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 5)
                arrow("chevron.right", "下一周") { shift(7) }
            }
            .padding(.horizontal, 2).frame(height: 30)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Ink.line, lineWidth: 0.8))
            Spacer(minLength: 3)
            if let error = plans.storageError ?? store.storageError {
                Button { message = error } label: { Image(systemName: "exclamationmark.triangle") }
                    .buttonStyle(.plain).help(error)
            }
            Menu {
                Button(pet.isVisible ? "隐藏桌面银桑" : "显示桌面银桑") {
                    if pet.isVisible { pet.hide() } else { pet.show() }
                }
                Button("奖品铺 · \(wallet.balance(history: store.history)) 银币") { panel = .shop }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 18))
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("更多选项").help("更多选项")
            Button(action: newFromToolbar) {
                Label("新建时间块", systemImage: "plus").font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 13).frame(height: 33)
                    .foregroundStyle(Color.white).background(Ink.teal, in: RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain).keyboardShortcut("n", modifiers: .command)
        }
        .padding(.leading, 83).padding(.trailing, 16).frame(height: 57)
        .background(Ink.card)
    }

    private func arrow(_ image: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: image).font(.system(size: 12, weight: .semibold))
                .frame(width: 26, height: 28).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(name).help(name)
    }

    private func shift(_ days: Int) {
        if let next = calendar.date(byAdding: .day, value: days, to: weekStart) {
            weekStart = next; selection = nil
        }
    }

    private func newFromToolbar() {
        let now = Date()
        let date: Date
        if let selection { date = selection }
        else if monday(containing: now) == weekStart { date = now }
        else { date = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: weekStart) ?? weekStart }
        let hour = calendar.dateInterval(of: .hour, for: date)?.start ?? date
        let rounded = Int(ceil(date.timeIntervalSince(hour) / 900))
        newBlock(hour.addingTimeInterval(Double(rounded * 900)), 30)
    }

    private func newBlock(_ start: Date, _ minutes: Int) { panel = .create(start, minutes) }

    private func editor(_ plan: PlannedBlock?, start: Date, minutes: Int) -> some View {
        CalendarEditor(plan: plan, start: start, minutes: minutes, canStart: store.active == nil,
                       onSave: { title, date, duration in
            let saved: Bool
            if let plan {
                saved = plans.update(id: plan.id, task: title, startsAt: date, minutes: duration)
                if saved && store.active?.planID == plan.id { store.updateTask(title) }
            } else { saved = plans.add(task: title, minutes: duration, startsAt: date) }
            if saved {
                weekStart = monday(containing: date); selection = date
                return nil
            }
            return plans.validationError ?? plans.storageError ?? "无法保存这个时间块。"
        }, onDelete: {
            guard let plan else { return false }
            return plans.remove(plan.id)
        }, onStart: {
            guard let plan else { return }
            guard store.start(task: plan.task, minutes: plan.minutes, planID: plan.id) else {
                panel = nil
                message = store.storageError ?? "当前无法开始这个时间块的计时。"
                return
            }
            focusAfterDismiss = true; panel = nil
        }, onComplete: {
            guard let plan else { return }
            if store.checkOff(planID: plan.id, task: plan.task, minutes: plan.minutes) {
                synchronizeCompletions(); panel = nil
            } else {
                panel = nil; message = store.storageError ?? "暂时无法保存完成记录。"
            }
        })
    }

    private func move(_ plan: PlannedBlock, _ date: Date, _ duration: Int) {
        if plans.update(id: plan.id, task: plan.task, startsAt: date, minutes: duration) {
            selection = date
        } else {
            message = plans.validationError ?? plans.storageError ?? "无法移动这个时间块。"
        }
    }

    private func synchronizeCompletions() {
        let dates = Dictionary(store.history.compactMap { item -> (UUID, Date)? in
            guard item.completed, let id = item.planID else { return nil }
            return (id, item.endedAt)
        }, uniquingKeysWith: min)
        for plan in plans.plans where plan.completedAt == nil {
            if let date = dates[plan.id] { _ = plans.markCompleted(plan.id, at: date) }
        }
    }

    private func showPending() {
        guard panel == nil else { return }
        if let completed = store.lastCompletion {
            panel = .reward(completed)
            store.dismissCompletion()
            NSSound(named: "Glass")?.play()
            if !NSApp.isActive { NSApp.requestUserAttention(.informationalRequest) }
        } else if focusAfterDismiss {
            focusAfterDismiss = false
            if store.active != nil { panel = .focus }
        }
    }
}
