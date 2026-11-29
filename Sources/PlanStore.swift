import Combine
import Foundation

struct PlannedBlock: Codable, Identifiable, Equatable {
    let id: UUID
    let task: String
    let minutes: Int
    let startsAt: Date
    var completedAt: Date? = nil

    var endsAt: Date { startsAt.addingTimeInterval(TimeInterval(minutes) * 60) }
}

@MainActor
final class PlanStore: ObservableObject {
    @Published private(set) var plans: [PlannedBlock] = []
    @Published private(set) var storageError: String?
    @Published private(set) var validationError: String?

    private struct Snapshot: Codable {
        let version: Int
        let plans: [PlannedBlock]
    }

    private let fileURL: URL
    private var canSave = true

    init(fileURL: URL? = nil, clock _: @escaping () -> Date = Date.init) {
        self.fileURL = fileURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "local.focusblocks", isDirectory: true)
            .appendingPathComponent("plans.json")
        do {
            let data = try Data(contentsOf: self.fileURL)
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
            guard snapshot.version == 1 else {
                canSave = false
                storageError = "请更新应用以读取这份时间安排。"
                return
            }
            plans = snapshot.plans.sorted { $0.startsAt < $1.startsAt }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return
        } catch {
            canSave = false
            storageError = "暂时无法读取本机的时间安排。"
        }
    }

    @discardableResult
    func add(task: String, minutes: Int, startsAt: Date) -> Bool {
        storePlan(id: UUID(), task: task, minutes: minutes, startsAt: startsAt, completedAt: nil)
    }

    @discardableResult
    func update(id: UUID, task: String, startsAt: Date, minutes: Int) -> Bool {
        guard let existing = plans.first(where: { $0.id == id }) else {
            validationError = "这个时间块已不存在。"
            return false
        }
        return storePlan(id: id, task: task, minutes: minutes, startsAt: startsAt, completedAt: existing.completedAt)
    }

    private func storePlan(id: UUID, task: String, minutes: Int, startsAt: Date, completedAt: Date?) -> Bool {
        validationError = nil
        guard (1...(7 * 24 * 60)).contains(minutes) else {
            validationError = "时间块最短 1 分钟，最长 7 天。"
            return false
        }
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
        let plan = PlannedBlock(id: id, task: trimmed.isEmpty ? "自由专注" : trimmed,
                                minutes: minutes, startsAt: startsAt, completedAt: completedAt)
        var updated = plans.filter { $0.id != id }
        guard !updated.contains(where: { plan.startsAt < $0.endsAt && $0.startsAt < plan.endsAt }) else {
            validationError = "这段时间已安排了任务，请换个开始时间或缩短时长。"
            return false
        }
        let index = updated.firstIndex { $0.startsAt > startsAt } ?? updated.endIndex
        updated.insert(plan, at: index)
        return save(updated)
    }

    @discardableResult
    func markCompleted(_ id: UUID, at date: Date = Date()) -> Bool {
        validationError = nil
        guard let index = plans.firstIndex(where: { $0.id == id }) else {
            validationError = "这个时间块已不存在。"
            return false
        }
        guard plans[index].completedAt == nil else { return true }
        var updated = plans
        updated[index].completedAt = date
        return save(updated)
    }

    @discardableResult
    func remove(_ id: UUID) -> Bool {
        validationError = nil
        guard plans.contains(where: { $0.id == id }) else { return true }
        return save(plans.filter { $0.id != id })
    }

    private func save(_ updated: [PlannedBlock]) -> Bool {
        guard canSave else { return false }
        do {
            let data = try JSONEncoder().encode(Snapshot(version: 1, plans: updated))
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            plans = updated
            storageError = nil
            return true
        } catch {
            storageError = "时间安排保存失败，请检查磁盘空间和文件权限。"
            return false
        }
    }
}
