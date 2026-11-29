import Foundation

@main
struct CalendarLinkCheck {
    @MainActor
    static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("blocks.json")
        var now = Date(timeIntervalSinceReferenceDate: 600)
        func open() -> BlockStore { BlockStore(fileURL: file, clock: { now }, startTimer: false) }

        let oldActive = UUID(), oldFinished = UUID()
        let fixture = """
        {"version":1,"active":{"id":"\(oldActive)","task":"旧计时","minutes":5,"startedAt":550,"endDate":850},
        "history":[{"id":"\(oldFinished)","task":"旧记录","minutes":2,"startedAt":400,"endedAt":520,"focusedSeconds":120,"completed":true}]}
        """
        try Data(fixture.utf8).write(to: file)
        var store = open()
        precondition(store.active?.id == oldActive && store.active?.planID == nil)
        precondition(store.history.first?.id == oldFinished && store.history[0].checkedOff == nil)
        store.finish()
        precondition(store.history[0].focusedSeconds == 50)
        let plan = UUID()
        precondition(store.start(task: "读稿", minutes: 30, planID: plan))
        now.addTimeInterval(128)
        store.pause()
        now.addTimeInterval(1000)
        store = open()
        precondition(store.active?.isPaused == true && store.active?.planID == plan)
        precondition(store.checkOff(planID: plan, task: "读稿", minutes: 30))
        let pausedRecord = store.history[0]
        precondition(pausedRecord.planID == plan && pausedRecord.focusedSeconds == 128 && pausedRecord.completed)
        precondition(store.lastCompletion == pausedRecord && rewardCoins(pausedRecord) > 0)
        precondition(!store.start(task: "已完成", minutes: 30, planID: plan))

        let manual = UUID()
        precondition(store.checkOff(planID: manual, task: " 备课 ", minutes: 240))
        let entry = store.history[0]
        precondition(entry.planID == manual && entry.checkedOff == true && entry.completed)
        precondition(entry.focusedSeconds == 0 && entry.startedAt == entry.endedAt)
        let totalCoins = store.history.map(rewardCoins).reduce(0,+)
        let saved = store.history
        for _ in 0..<3 {
            store = open()
            precondition(store.lastCompletion == nil)
            precondition(store.checkOff(planID: manual, task: "备课", minutes: 240))
            precondition(store.lastCompletion == nil && saved == store.history)
            precondition(store.history.map(rewardCoins).reduce(0,+) == totalCoins)
        }

        let expired = UUID()
        precondition(store.start(task: "写作", minutes: 1, planID: expired))
        let deadline = now.addingTimeInterval(60)
        now.addTimeInterval(4000)
        store = open()
        precondition(store.lastCompletion?.planID == expired && store.history[0].endedAt == deadline)
        precondition(store.history[0].focusedSeconds == 60)
        let finalEntries = store.history
        store = open()
        precondition(store.active == nil && store.lastCompletion == nil && store.history == finalEntries)
        print("Legacy, linked pause/check-off, manual zero-focus, idempotent reward, and expired restart checks passed.")

        let ioFailure = UUID()
        precondition(store.start(task: "测试写入失败", minutes: 3, planID: ioFailure))
        let original = store.active!
        let backup = dir.appendingPathComponent("previous")
        try FileManager.default.moveItem(at: file, to: backup)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        let claimed = store.checkOff(planID: ioFailure, task: "测试写入失败", minutes: 3)
        let pendingAfterFailure = store.active?.id == original.id
        let creditedInMemory = store.history.contains { $0.planID == ioFailure && $0.completed }
        try FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: backup, to: file)
        let restored = open()
        precondition(restored.active?.id == original.id && restored.history == finalEntries)
        if claimed || !pendingAfterFailure || creditedInMemory {
            print("FAILED disk failure atomicity: checkOff returned \(claimed), pending retained \(pendingAfterFailure), credited in memory \(creditedInMemory), disk has pre-completion timer")
            exit(1)
        }
        precondition(store.storageError != nil)
        precondition(store.checkOff(planID: ioFailure, task: "测试写入失败", minutes: 3))
        precondition(store.storageError == nil)
        let committed = open()
        precondition(committed.active == nil && committed.history.count == finalEntries.count + 1)
        precondition(committed.history[0].planID == ioFailure && committed.history[0].id == original.id)
        precondition(committed.lastCompletion == nil)
        print("Disk-failure rollback and durable retry checks passed.")
    }
}
