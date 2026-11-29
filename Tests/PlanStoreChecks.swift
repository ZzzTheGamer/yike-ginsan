import Foundation

@main
struct PlanStoreChecks {
    @MainActor
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        try checkCalendar(in: directory.appendingPathComponent("calendar.json"), now: now)
        try checkOldSnapshot(in: directory.appendingPathComponent("legacy.json"), now: now)
        try checkStorageFailures(in: directory, now: now)
        print("Calendar model checks passed")
    }

    @MainActor
    static func checkCalendar(in url: URL, now: Date) throws {
        let store = PlanStore(fileURL: url, clock: { now })
        precondition(store.storageError == nil && store.plans.isEmpty)
        precondition(store.add(task: "  复盘  ", minutes: 1, startsAt: now.addingTimeInterval(-60)))
        precondition(store.plans[0].task == "复盘")
        precondition(store.add(task: "  ", minutes: 45, startsAt: now))
        precondition(store.plans[1].task == "自由专注")
        let tomorrow = now.addingTimeInterval(86400)
        precondition(!store.add(task: "无效", minutes: 0, startsAt: tomorrow))
        precondition(!store.add(task: "太长", minutes: 10081, startsAt: tomorrow))
        precondition(store.add(task: "整周", minutes: 10080, startsAt: tomorrow))
        precondition(!store.add(task: "冲突", minutes: 1, startsAt: tomorrow.addingTimeInterval(86399)))
        let id = store.plans[1].id
        let baseline = store.plans
        precondition(!store.update(id: id, task: "冲突", startsAt: now.addingTimeInterval(-30), minutes: 5))
        precondition(store.validationError != nil && store.plans == baseline)
        precondition(store.markCompleted(id, at: now))
        precondition(store.markCompleted(id, at: tomorrow))
        precondition(store.update(id: id, task: "  完成编校  ", startsAt: now.addingTimeInterval(600), minutes: 30))
        let edited = store.plans[1]
        precondition(edited.id == id && edited.task == "完成编校" && edited.completedAt == now)
        precondition(store.validationError == nil)
        precondition(PlanStore(fileURL: url).plans == store.plans)
        precondition(!store.update(id: UUID(), task: "删除后", startsAt: now, minutes: 30))
        precondition(!store.markCompleted(UUID()))
        precondition(store.remove(id))
        precondition(PlanStore(fileURL: url).plans == store.plans)
    }

    @MainActor
    static func checkOldSnapshot(in url: URL, now: Date) throws {
        let id = UUID()
        // A literal v1 fixture excludes completedAt, as did builds before the calendar.
        let json = """
        {"version":1,"plans":[{"id":"\(id.uuidString)","task":"旧版安排","minutes":90,"startsAt":0}]}
        """
        try Data(json.utf8).write(to: url)
        let store = PlanStore(fileURL: url)
        precondition(store.plans.count == 1 && store.plans[0].id == id && store.plans[0].completedAt == nil)
        precondition(store.markCompleted(id, at: now))
        precondition(PlanStore(fileURL: url).plans[0].completedAt == now)
    }

    @MainActor
    static func checkStorageFailures(in directory: URL, now: Date) throws {
        let url = directory.appendingPathComponent("corrupt.json")
        for invalid in ["broken", "{\"version\":99,\"plans\":[]}"] {
            let bytes = Data(invalid.utf8)
            try bytes.write(to: url)
            let store = PlanStore(fileURL: url)
            precondition(store.storageError != nil && !store.add(task: "", minutes: 5, startsAt: now))
            let preserved = try Data(contentsOf: url)
            precondition(preserved == bytes)
        }
        let parent = directory.appendingPathComponent("live")
        let planURL = parent.appendingPathComponent("plans.json")
        let store = PlanStore(fileURL: planURL)
        precondition(store.add(task: "保留", minutes: 30, startsAt: now))
        let previous = store.plans
        // Simulate the app's data directory becoming unwritable between two saves.
        let moved = directory.appendingPathComponent("backup")
        try FileManager.default.moveItem(at: parent, to: moved)
        try Data("not a directory".utf8).write(to: parent)
        precondition(!store.markCompleted(previous[0].id, at: now))
        precondition(store.storageError != nil && store.plans == previous)
        try FileManager.default.removeItem(at: parent)
        try FileManager.default.moveItem(at: moved, to: parent)
        precondition(PlanStore(fileURL: planURL).plans == previous)
        precondition(store.markCompleted(previous[0].id, at: now) && store.storageError == nil)
    }
}
