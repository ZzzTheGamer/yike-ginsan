import Combine
import Foundation

struct ActiveBlock: Identifiable, Codable, Equatable {
    let id: UUID
    var task: String
    let minutes: Int
    let startedAt: Date
    let planID: UUID?
    private(set) var endDate: Date?
    private var pausedRemaining: TimeInterval?

    init(task: String, minutes: Int, startedAt: Date, planID: UUID? = nil) {
        self.planID = planID
        self.id = UUID()
        self.task = task
        self.minutes = minutes
        self.startedAt = startedAt
        self.endDate = startedAt.addingTimeInterval(TimeInterval(minutes) * 60)
    }

    var isPaused: Bool { endDate == nil }

    private var duration: TimeInterval { TimeInterval(minutes) * 60 }

    private func remaining(at now: Date) -> TimeInterval {
        let interval = endDate?.timeIntervalSince(now) ?? pausedRemaining ?? 0
        return min(duration, max(0, interval))
    }

    func remainingSeconds(at now: Date = Date()) -> Int {
        Int(ceil(remaining(at: now)))
    }

    func focusedSeconds(at now: Date = Date()) -> Int {
        Int(floor(duration - remaining(at: now)))
    }

    fileprivate mutating func pause(at now: Date) {
        pausedRemaining = remaining(at: now)
        endDate = nil
    }

    fileprivate mutating func resume(at now: Date) {
        endDate = now.addingTimeInterval(remaining(at: now))
        pausedRemaining = nil
    }
}

struct FinishedBlock: Identifiable, Codable, Equatable {
    let id: UUID
    var task: String
    let minutes: Int
    let startedAt: Date
    let endedAt: Date
    let focusedSeconds: Int
    let completed: Bool
    var planID: UUID? = nil
    var checkedOff: Bool? = nil
}

@MainActor
final class BlockStore: ObservableObject {
    @Published private(set) var active: ActiveBlock?
    @Published private(set) var history: [FinishedBlock] = []
    @Published private(set) var lastCompletion: FinishedBlock?
    @Published private(set) var now: Date
    @Published private(set) var storageError: String?

    private struct Snapshot: Codable {
        var version = 1
        let active: ActiveBlock?
        let history: [FinishedBlock]
    }

    private let fileURL: URL
    private let clock: () -> Date
    private var timer: AnyCancellable?
    private var canWrite = true

    init(fileURL: URL? = nil, clock: @escaping () -> Date = Date.init, startTimer: Bool = true) {
        self.fileURL = fileURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "local.focusblocks", isDirectory: true)
            .appendingPathComponent("blocks.json")
        self.clock = clock
        self.now = clock()
        restore()
        refresh(now: clock())
        if startTimer {
            timer = Timer.publish(every: 1, on: .main, in: .common)
                .autoconnect()
                .sink { [weak self] date in self?.refresh(now: date) }
        }
    }

    nonisolated static func randomMinutes(in range: ClosedRange<Int> = 15...45) -> Int {
        let low = min(1440, max(1, range.lowerBound))
        let high = min(1440, max(1, range.upperBound))
        return Int.random(in: low...high)
    }

    @discardableResult
    func start(task: String, minutes: Int, planID: UUID? = nil) -> Bool {
        let date = clock()
        refresh(now: date)
        guard active == nil, (1...10080).contains(minutes) else { return false }
        if let planID, history.contains(where: { $0.planID == planID && $0.completed }) { return false }
        let block = ActiveBlock(task: cleanedTask(task), minutes: minutes, startedAt: date, planID: planID)
        guard persist(active: block, history: history) else { return false }
        active = block
        now = date
        return true
    }

    func updateTask(_ task: String) {
        refresh(now: clock())
        guard var block = active else { return }
        block.task = cleanedTask(task)
        guard block != active else { return }
        if persist(active: block, history: history) { active = block }
    }

    func pause() {
        let date = clock()
        refresh(now: date)
        guard var block = active, !block.isPaused else { return }
        block.pause(at: date)
        if persist(active: block, history: history) { active = block }
    }

    func resume() {
        let date = clock()
        refresh(now: date)
        guard var block = active, block.isPaused else { return }
        block.resume(at: date)
        if persist(active: block, history: history) { active = block }
    }

    func finish() {
        let date = clock()
        refresh(now: date)
        if let block = active {
            archive(block, endedAt: date, completed: false)
        }
    }

    func complete() {
        let date = clock()
        refresh(now: date)
        if let block = active {
            archive(block, endedAt: date, completed: true)
        }
    }

    @discardableResult
    func checkOff(planID: UUID, task: String, minutes: Int) -> Bool {
        if history.contains(where: { $0.planID == planID && $0.completed }) { return true }
        if active?.planID == planID {
            complete()
            return history.contains(where: { $0.planID == planID && $0.completed })
        }
        let date = clock()
        let result = FinishedBlock(id: UUID(), task: cleanedTask(task), minutes: minutes,
                                   startedAt: date, endedAt: date, focusedSeconds: 0,
                                   completed: true, planID: planID, checkedOff: true)
        let updated = [result] + history
        guard persist(active: active, history: updated) else { return false }
        history = updated
        lastCompletion = result
        return true
    }

    func dismissCompletion() {
        lastCompletion = nil
    }

    func refresh(now date: Date = Date()) {
        if active != nil || !Calendar.current.isDate(now, equalTo: date, toGranularity: .minute) { now = date }
        if let block = active, let deadline = block.endDate, deadline <= date {
            archive(block, endedAt: deadline, completed: true)
        }
    }

    private func cleanedTask(_ task: String) -> String {
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "自由专注" : trimmed
    }

    private func archive(_ block: ActiveBlock, endedAt date: Date, completed: Bool) {
        let finished = FinishedBlock(id: block.id, task: block.task, minutes: block.minutes,
                                     startedAt: block.startedAt, endedAt: date,
                                     focusedSeconds: block.focusedSeconds(at: date), completed: completed, planID: block.planID)
        let updated = [finished] + history
        guard persist(active: nil, history: updated) else { return }
        history = updated
        active = nil
        if completed { lastCompletion = finished }
    }

    private func restore() {
        do {
            let data = try Data(contentsOf: fileURL)
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
            guard snapshot.version == 1 else {
                canWrite = false
                storageError = "这份记录来自其他版本。请更新应用以读取和保存记录。"
                return
            }
            active = snapshot.active
            history = snapshot.history
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return
        } catch {
            // Keep an unreadable history intact so a later session can recover it.
            canWrite = false
            storageError = "无法读取本机记录。本次更改将暂存在当前窗口。"
        }
    }

    private func persist(active: ActiveBlock?, history: [FinishedBlock]) -> Bool {
        guard canWrite else { return false }
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(Snapshot(active: active, history: history))
            try data.write(to: fileURL, options: .atomic)
            storageError = nil
            return true
        } catch {
            storageError = "记录暂时无法保存到这台 Mac。"
            return false
        }
    }
}
