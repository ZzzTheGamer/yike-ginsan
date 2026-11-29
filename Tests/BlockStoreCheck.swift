import Foundation

@main
struct BlockStoreCheck {
    @MainActor
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("blocks.json")
        var date = Date(timeIntervalSince1970: 1_800_000_000)
        func opened() -> BlockStore {
            BlockStore(fileURL: file, clock: { date }, startTimer: false)
        }

        var store = opened()
        precondition(store.storageError == nil && store.history.isEmpty)
        precondition(!store.start(task: "", minutes: 0))
        precondition(store.start(task: "   ", minutes: 2))
        precondition(store.active?.task == "自由专注")
        precondition(!store.start(task: "其他任务", minutes: 1))
        store.updateTask("  读书  ")
        date.addTimeInterval(19.75)
        store.pause()
        let paused = store.active!
        precondition(paused.isPaused && paused.remainingSeconds(at: date) == 101)
        date.addTimeInterval(600)
        store = opened()
        precondition(store.active == paused)
        store.resume()
        precondition(store.active?.remainingSeconds(at: date) == 101)
        date.addTimeInterval(12.25)
        store.finish()
        let early = store.history[0]
        precondition(!early.completed && early.focusedSeconds == 32 && early.task == "读书")
        precondition(store.lastCompletion == nil)
        store = opened()
        precondition(store.active == nil && store.history == [early])

        precondition(store.start(task: "写作", minutes: 1))
        let expectedEnd = date.addingTimeInterval(60)
        // Reopen after a long sleep or quit, then reconcile repeatedly.
        date.addTimeInterval(86_400)
        store = opened()
        let automatic = store.history[0]
        precondition(store.lastCompletion == automatic)
        precondition(automatic.endedAt == expectedEnd && automatic.focusedSeconds == 60)
        precondition(automatic.completed && store.active == nil)
        store.refresh(now: date)
        store.finish()
        store = opened()
        precondition(store.history == [automatic, early])
        precondition(store.lastCompletion == nil)

        precondition(store.start(task: "回电话", minutes: 15))
        date.addTimeInterval(14)
        store.complete()
        let confirmed = store.history[0]
        precondition(confirmed.completed && confirmed.focusedSeconds == 14 && confirmed.endedAt == date)
        precondition(store.lastCompletion == confirmed && store.active == nil)
        store.dismissCompletion()
        precondition(store.lastCompletion == nil && store.history.count == 3)
        store = opened()
        precondition(store.lastCompletion == nil && store.history[0] == confirmed)

        precondition(BlockStore.randomMinutes(in: 42...42) == 42)
        for _ in 0..<100 {
            precondition((15...45).contains(BlockStore.randomMinutes()))
        }
        let unreadable = Data("broken file".utf8)
        try unreadable.write(to: file)
        store = opened()
        precondition(store.storageError != nil)
        store.start(task: "临时", minutes: 1)
        let originalData = try Data(contentsOf: file)
        precondition(originalData == unreadable)
        print("Passed restoration, pause/resume, early finish, manual completion, deadlines, one-shot completion events, random ranges, and file preservation.")
    }
}
