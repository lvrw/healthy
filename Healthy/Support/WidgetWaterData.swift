import Foundation

/// O2：iPhone 主屏小组件与主 App 共享的「今日饮水」数据与打卡队列（App Group）。
///
/// 与手表侧 `WaterShared` 同一套模式的本机共享层：
/// - 主 App 在每次合并（WaterMerge.merge）后把「今日饮水量 + 喝水目标」写入 App Group，
///   并主动 reload 小组件时间线；小组件自身不读 HealthKit，保证口径与主 App 一致；
/// - 小组件「+250ml」按钮只往 App Group 的待处理队列里排队，由主 App
///   （AppModel.syncIfNeeded）在下次启动 / 回前台时落库 —— 复用 WaterShared
///   「先入队、消费成功后按 id 移除」的语义，点按不会因为 App 没开而丢数据；
/// - 队列 id 即 ActionCheckIn.syncID，主 App 按 syncID 幂等去重，重复消费不会双计。
///
/// 三个 target（主 App / HealthyTests / HealthyWidget 扩展）编译同一份源码，键名只有一处定义。
enum WidgetWaterData {
    static let suiteName = "group.cn.rw.healthy"
    static let waterTodayKey = "healthy.widget.waterTodayMl"
    static let waterTargetKey = "healthy.widget.waterTargetMl"
    static let pendingKey = "healthy.widget.pendingWater"
    /// 小组件一键打卡的固定杯量。
    static let defaultCupMl: Double = 250
    /// 待处理队列上限：小组件点按在 App 长期不开时最多累计这么多杯，防止 UserDefaults 无限增长。
    static let maxPendingCount = 50

    struct Snapshot: Sendable, Equatable, Codable {
        /// 今日合并总量（毫升）；当天没有任何饮水数据时为 nil。
        let todayMl: Double?
        /// 生效的喝水目标（毫升）。
        let targetMl: Double
    }

    struct PendingWater: Sendable, Equatable, Codable {
        let id: String
        let amountMl: Double
        let date: Date
    }

    private static func sharedDefaults() -> UserDefaults? {
        UserDefaults(suiteName: suiteName)
    }

    // MARK: - 今日快照（主 App 写，小组件读）

    static func store(
        todayMl: Double?,
        targetMl: Double,
        defaults: UserDefaults = sharedDefaults() ?? .standard
    ) {
        let snapshot = Snapshot(todayMl: todayMl, targetMl: targetMl)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: waterTodayKey)
    }

    /// 小组件读取当前快照；主 App 从未写入（从未打开过）时返回 nil，由小组件显示占位文案。
    static func readSnapshot(defaults: UserDefaults = sharedDefaults() ?? .standard) -> Snapshot? {
        guard let data = defaults.data(forKey: waterTodayKey) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    // MARK: - 打卡队列（小组件写，主 App 消费）

    /// 排队一杯饮水；返回排队成功的记录（App Group 不可用时返回 nil）。
    static func enqueuePending(
        amountMl: Double = defaultCupMl,
        date: Date = .now,
        id: String = UUID().uuidString,
        defaults: UserDefaults = sharedDefaults() ?? .standard
    ) -> PendingWater? {
        guard amountMl > 0 else { return nil }
        var pending = pendingIDs(defaults: defaults)
        let item = PendingWater(id: id, amountMl: amountMl, date: date)
        pending.append(item)
        if pending.count > maxPendingCount {
            pending.removeFirst(pending.count - maxPendingCount)
        }
        guard let data = try? JSONEncoder().encode(pending) else { return nil }
        defaults.set(data, forKey: pendingKey)
        return item
    }

    /// 只读快照，不修改队列；消费方在「打卡落库成功」之后逐条调用 removePending(id:)。
    static func pending(
        defaults: UserDefaults = sharedDefaults() ?? .standard
    ) -> [PendingWater] {
        guard let data = defaults.data(forKey: pendingKey) else { return [] }
        return (try? JSONDecoder().decode([PendingWater].self, from: data)) ?? []
    }

    /// 按 id 移除；整条队列写回而非整体清空，避免误删消费期间新排队的项目。
    static func removePending(id: String, defaults: UserDefaults = sharedDefaults() ?? .standard) {
        var pending = pending(defaults: defaults)
        pending.removeAll { $0.id == id }
        guard let data = try? JSONEncoder().encode(pending) else { return }
        defaults.set(data, forKey: pendingKey)
    }

    private static func pendingIDs(defaults: UserDefaults) -> [PendingWater] {
        guard let data = defaults.data(forKey: pendingKey) else { return [] }
        return (try? JSONDecoder().decode([PendingWater].self, from: data)) ?? []
    }
}
