import SwiftUI

struct CalendarEditor: View {
    let plan: PlannedBlock?
    let canStart: Bool
    let onSave: (String, Date, Int) -> String?
    let onDelete: () -> Bool
    let onStart: () -> Void
    let onComplete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var titleFocused: Bool
    @State private var task: String
    @State private var startsAt: Date
    @State private var endsAt: Date
    @State private var failure: String?
    @State private var confirmDeletion = false

    init(plan: PlannedBlock?, start: Date, minutes: Int, canStart: Bool,
         onSave: @escaping (String, Date, Int) -> String?,
         onDelete: @escaping () -> Bool, onStart: @escaping () -> Void,
         onComplete: @escaping () -> Void) {
        self.plan = plan
        self.canStart = canStart
        self.onSave = onSave
        self.onDelete = onDelete
        self.onStart = onStart
        self.onComplete = onComplete
        let initialStart = plan?.startsAt ?? Self.minuteStart(start)
        let initialEnd = plan?.endsAt ?? initialStart.addingTimeInterval(Double(minutes) * 60)
        _task = State(initialValue: plan?.task ?? "")
        _startsAt = State(initialValue: initialStart)
        _endsAt = State(initialValue: initialEnd)
    }

    private static func minuteStart(_ value: Date) -> Date {
        Calendar.current.dateInterval(of: .minute, for: value)?.start ?? value
    }

    private var duration: Int {
        Int((endsAt.timeIntervalSince(startsAt) / 60).rounded())
    }

    private var durationText: String {
        let hours = duration / 60
        let minutes = duration % 60
        if hours == 0 { return "\(minutes) 分钟" }
        if minutes == 0 { return "\(hours) 小时" }
        return "\(hours) 小时 \(minutes) 分"
    }

    private var rangeError: String? {
        if duration < 1 { return "结束时间应晚于开始时间，至少留出 1 分钟。" }
        if duration > 10080 { return "一个时间块最多可以安排 7 天。" }
        return nil
    }

    private var hasEdits: Bool {
        guard let plan else { return true }
        return task != plan.task || startsAt != plan.startsAt || endsAt != plan.endsAt
    }

    private var startSelection: Binding<Date> {
        Binding(get: { startsAt }, set: { next in
            let previousDuration = max(60, endsAt.timeIntervalSince(startsAt))
            startsAt = Self.minuteStart(next)
            endsAt = startsAt.addingTimeInterval(previousDuration)
            failure = nil
        })
    }

    private var endSelection: Binding<Date> {
        Binding(get: { endsAt }, set: { next in
            endsAt = Self.minuteStart(next)
            failure = nil
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("任务").font(.system(size: 12, weight: .semibold)).foregroundStyle(Ink.muted)
                    TextField("这段时间想做什么？", text: $task)
                        .font(.system(size: 16, weight: .medium))
                        .textFieldStyle(.plain)
                        .padding(.horizontal, 12).frame(height: 42)
                        .background(Ink.card, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(titleFocused ? Ink.teal : Ink.line, lineWidth: titleFocused ? 1.5 : 1))
                        .focused($titleFocused)
                        .accessibilityLabel("任务名称")
                        .onChange(of: task) { _ in failure = nil }
                        .onSubmit { if hasEdits { save() } }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("时段").font(.system(size: 12, weight: .semibold)).foregroundStyle(Ink.muted)
                        if rangeError == nil {
                            Text(verbatim: durationText)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Ink.teal)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Ink.ice.opacity(0.28), in: Capsule())
                        }
                        Spacer()
                        Button {
                            endsAt = startsAt.addingTimeInterval(Double(Int.random(in: 15...45)) * 60)
                            failure = nil
                        } label: {
                            Label("随机时长", systemImage: "dice")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.muted)
                        }
                        .buttonStyle(.plain)
                        .help("随机选择 15 至 45 分钟，开始时间保持不变")
                    }
                    VStack(spacing: 0) {
                        timeRow("开始", selection: startSelection)
                        Divider().overlay(Ink.line.opacity(0.5))
                        timeRow("结束", selection: endSelection)
                    }
                    .background(Ink.card, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Ink.line))
                }
                if let problem = failure ?? rangeError {
                    Label(problem, systemImage: "exclamationmark.circle")
                        .font(.system(size: 12)).foregroundStyle(Ink.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("提示，\(problem)")
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 23)

            Divider().overlay(Ink.line.opacity(0.4))
            actions.padding(.horizontal, 24).padding(.vertical, 15)
        }
        .frame(width: 456)
        .foregroundStyle(Ink.ink)
        .background(Ink.paper)
        .tint(Ink.teal)
        .environment(\.locale, chineseLocale)
        .environment(\.colorScheme, .light)
        .onAppear { if plan == nil { titleFocused = true } }
        .alert("删除这个时间块？", isPresented: $confirmDeletion) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                if onDelete() {
                    dismiss()
                } else {
                    failure = "删除失败，请再试一次。"
                }
            }
        } message: {
            Text("“\(plan?.task ?? task)”将从日历中移除。")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "calendar")
                .font(.system(size: 17, weight: .medium)).foregroundStyle(Ink.teal)
                .frame(width: 31, height: 31)
                .background(Ink.ice.opacity(0.38), in: RoundedRectangle(cornerRadius: 7))
            Text(plan == nil ? "新建时间块" : "编辑时间块")
                .font(.system(size: 23, weight: .bold))
            if plan?.completedAt != nil {
                Label("已完成", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.teal)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(Ink.muted)
                    .frame(width: 26, height: 26)
                    .background(Ink.line.opacity(0.4), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("关闭时间块编辑窗口")
        }
        .padding(.horizontal, 24).padding(.top, 21).padding(.bottom, 23)
    }

    private func timeRow(_ label: String, selection: Binding<Date>) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: label).font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.muted)
            Spacer()
            DatePicker("\(label)日期", selection: selection, displayedComponents: .date)
                .labelsHidden().datePickerStyle(.compact)
                .accessibilityLabel("\(label)日期")
            DatePicker("\(label)时间", selection: selection, displayedComponents: .hourAndMinute)
                .labelsHidden().datePickerStyle(.stepperField)
                .accessibilityLabel("\(label)时间")
        }
        .padding(.horizontal, 12).frame(height: 43)
    }

    private var actions: some View {
        HStack(spacing: 10) {
            if plan != nil {
                Menu {
                    Button("删除时间块…", role: .destructive) { confirmDeletion = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton).fixedSize()
                .accessibilityLabel("更多操作")
                .help("更多操作")
            }
            Spacer()
            if hasEdits {
                Button(plan == nil ? "添加到日历" : "保存更改") { save() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(rangeError != nil)
            } else if plan?.completedAt == nil {
                Button {
                    onStart()
                } label: {
                    Label("开始计时", systemImage: "play.fill")
                }
                .buttonStyle(.bordered).controlSize(.large)
                .disabled(!canStart)
                .help(canStart ? "为这个任务开始专注计时" : "请先结束正在进行的计时")
                Button("标记完成", action: onComplete)
                    .buttonStyle(.borderedProminent).controlSize(.large)
            } else {
                Button("关闭") { dismiss() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func save() {
        if let rangeError { failure = rangeError; return }
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
        if let error = onSave(trimmed.isEmpty ? "自由专注" : trimmed, startsAt, duration) {
            failure = error
        } else {
            dismiss()
        }
    }
}
