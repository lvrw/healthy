import Foundation
import HealthKit
import SwiftData

@MainActor
final class SyncCoordinator {
    enum Reason {
        case launch
        case manual
        case fullBackfill
    }

    static let schemaVersionKey = "healthy.syncSchemaVersion"
    /// v6：新增饮水与饮食字段。
    /// v7：dietaryCaffeineMg 改为「外部 + 本 App 打卡」合并总量，新增 external/local
    /// 拆分字段，老用户需全量回填 118 天，避免历史咖啡因被误清零。
    /// v8：DailyMetrics 新增 basalEnergyKcal（静息能量），老用户需全量回填历史日
    /// 才能算出基础代谢的近 28 天均值。
    /// v9：活动 / 锻炼 / 站立改用 HKActivitySummary 官方圆环口径，并新增三个圆环目标
    /// 字段；老用户需全量回填历史日，让历史三环也和健身 App 对齐。
    static let currentSchemaVersion = 9
    static let authVersionKey = "healthy.authSchemaVersion"
    /// v4：readTypes 补上出生日期 / 性别两个 HKCharacteristicType。
    /// v5：readTypes 补上饮食 / 饮水类型，并首次申请 dietaryWater 写入权限。
    /// v6：writeTypes 增加 dietaryCaffeine，老用户需重新走一次授权请求
    /// （拒绝写入不影响只读同步）。
    /// v7：writeTypes 增加碳水 / 蛋白质 / 脂肪，饮品快捷项要一次写入 4 类样本。
    /// v8：writeTypes 增加膳食能量 / 膳食纤维 / 糖 / 钠，一顿饭要一次写入 7 类样本。
    /// v9：readTypes 增加 basalEnergyBurned（静息能量），老用户需重新授权一次。
    /// v10：readTypes 增加 HKActivitySummaryType（健身圆环摘要），老用户需重新授权一次。
    static let currentAuthVersion = 10

    private let service: HealthKitService
    private let context: ModelContext
    private let calendar: Calendar
    private let lastSyncKey = "healthy.lastSyncAt"
    /// 写回对账失败的待补做标记。对账失败（如无写权限）时置位，
    /// 下次任一同步入口都会再走一遍 reconcileWater，把本地已改 / HealthKit 未写的分叉补回。
    private static let pendingReconcileKey = "healthy.pendingReconcile"
    private static let pendingReconcileMessageKey = "healthy.pendingReconcileMessage"

    /// 是否存在上次未完成、等待补做的写回对账。
    static func hasPendingReconcile() -> Bool {
        UserDefaults.standard.bool(forKey: pendingReconcileKey)
    }

    /// 上次对账失败的原因，供设置页在状态文案之外单独提示（不新增 WaterSyncStatus 接口）。
    static func pendingReconcileMessage() -> String? {
        UserDefaults.standard.string(forKey: pendingReconcileMessageKey)
    }

    /// 标记对账失败并写入日志；状态文案本身由 WaterSyncStatus.set 承载。
    private func markReconcilePending(_ message: String) {
        UserDefaults.standard.set(true, forKey: Self.pendingReconcileKey)
        UserDefaults.standard.set(message, forKey: Self.pendingReconcileMessageKey)
        appLog(.warning, "Sync", "写回对账失败，已标记待补做：\(message)")
    }

    /// 对账全部成功后清除待补做标记，避免状态面板长期挂着过期告警。
    private func clearReconcilePending() {
        UserDefaults.standard.set(false, forKey: Self.pendingReconcileKey)
        UserDefaults.standard.removeObject(forKey: Self.pendingReconcileMessageKey)
    }

    init(service: HealthKitService = HealthKitService(), context: ModelContext, calendar: Calendar = .current) {
        self.service = service
        self.context = context
        self.calendar = calendar
    }

    func requestAuthorization() async throws -> Bool {
        try await service.requestAuthorization()
    }

    func shouldSyncOnActivate() -> Bool {
        guard let last = UserDefaults.standard.object(forKey: lastSyncKey) as? Date else {
            return true
        }
        return Date.now.timeIntervalSince(last) > 600
    }

    func sync(reason: Reason) async throws -> Int {
        let perfToken = PerformanceTrace.shared.begin(
            "同步 · 全量 (\(reason == .manual ? "手动" : reason == .fullBackfill ? "回填" : "启动"))",
            category: .sync
        )
        defer { PerformanceTrace.shared.end(perfToken) }
        let status = await service.authorizationRequestStatus()
        guard status == .unnecessary else {
            throw HealthKitError.authorizationRequired
        }

        let days: Int
        switch reason {
        case .manual, .fullBackfill:
            days = 118
        case .launch:
            let count = try context.fetchCount(FetchDescriptor<DailyMetrics>())
            days = count == 0 ? 118 : 3
        }

        appLog(.info, "Sync", "开始同步 reason=\(reason) days=\(days) tz=\(calendar.timeZone.identifier)")
        // 上一轮写回失败过：本轮同步末尾会再走一次 reconcileWater 补做，先把原因记进日志便于追踪。
        if Self.hasPendingReconcile() {
            appLog(
                .warning, "Sync",
                "存在上次未完成的写回对账（\(Self.pendingReconcileMessage() ?? "原因未知")），本轮同步后补做"
            )
        }
        // 训练心率区间需要最大心率：由本机/健康档案年龄推算（Tanaka 公式 208 − 0.7×年龄）。
        let maxHeartRate = UserProfile.load().effective(healthKitAge: nil, healthKitMale: nil).chronologicalAge
            .map { 208 - 0.7 * $0 }
        let dtos = try await service.fetchDailyMetrics(days: days, calendar: calendar, maxHeartRate: maxHeartRate)
        // 只取本轮窗口内的行：launch 模式 days=3，旧实现每次启动都要全表读 60~118 行再只为改 3 行。
        let windowStart = DayKey.addingDays(
            -(days - 1),
            to: DayKey.startOfDay(.now, calendar: calendar),
            calendar: calendar
        )
        let existing = try context.fetch(
            FetchDescriptor<DailyMetrics>(predicate: #Predicate { $0.date >= windowStart })
        )
        // SwiftData 没有 dayKey 唯一约束，并发同步可能落两行同一天；
        // uniqueKeysWithValues 遇重复键会直接 trap，改为保留 updatedAt 较新的一条。
        var rowsByKey = Dictionary(existing.map { ($0.dayKey, $0) }) { current, incoming in
            incoming.updatedAt >= current.updatedAt ? incoming : current
        }
        var inserted = 0

        for dto in dtos where dto.sourceFlags != 0 {
            if let row = rowsByKey[dto.dayKey] {
                row.apply(dto)
            } else {
                let row = DailyMetrics(dayKey: dto.dayKey, date: dto.date)
                row.apply(dto)
                context.insert(row)
                rowsByKey[dto.dayKey] = row
                inserted += 1
            }
            // DTO 的 dietary* 是纯外部量；清掉本地 meal 快照，
            // 让接下来的 WaterMerge 从「纯外部量 + 本轮本地量」重新合并。
            rowsByKey[dto.dayKey]?.clearLocalMealSnapshot()
        }

        try context.save()

        // 双向同步：先把本地打卡合并进每日快照，再与 HealthKit 做全量对账。
        // 对账失败（例如用户没有授予写入权限）不阻断只读同步与评分。
        try WaterMerge.merge(into: context, calendar: calendar)
        await reconcileWater()
        try await ScoreStore.recomputeAll(in: context, calendar: calendar)
        UserDefaults.standard.set(Date.now, forKey: lastSyncKey)
        UserDefaults.standard.set(Self.currentSchemaVersion, forKey: Self.schemaVersionKey)
        let todayKey = DayKey.key(for: DayKey.startOfDay(.now), calendar: calendar)
        appLog(
            .info, "Sync",
            "同步完成 reason=\(reason) dtos=\(dtos.count) inserted=\(inserted) "
            + "todaySteps=\(rowsByKey[todayKey]?.steps.map { Int($0.rounded()) }.map(String.init) ?? "nil")"
        )
        return inserted
    }

    /// 回前台 / 激活时的今日轻量刷新：步数 + 健身三环一次取完、一次落库、一次重算评分。
    ///
    /// 旧实现是 `refreshTodaySteps` 与 `refreshTodayActivityRings` 两个独立方法：
    /// 各自 fetch 全表 DailyMetrics、各自跑一遍 `ScoreStore.recomputeAll`。
    /// 真机日志里 12:37:28 那一次回前台就是 步数 590ms + 三环 2188ms 两段串行占住主线程，
    /// 同秒健康页还在做 1407ms 派生重算，用户感知就是切页顿住。
    /// 现在 HealthKit 两个查询并发、数据库只读写一次、评分只算一轮。
    func refreshTodaySnapshot() async {
        let perfToken = PerformanceTrace.shared.begin("同步 · 今日步数与三环刷新", category: .sync)
        defer { PerformanceTrace.shared.end(perfToken) }
        async let stepsTask = service.todayStepCount(calendar: calendar)
        async let ringsTask = service.todayActivitySummary(calendar: calendar)
        let steps = await stepsTask
        let ring = await ringsTask
        guard steps != nil || ring != nil else {
            appLog(.debug, "Sync", "今日刷新：步数与三环都没有数据（可能未授权或今天没有记录）")
            return
        }
        let key = DayKey.key(for: DayKey.startOfDay(.now, calendar: calendar), calendar: calendar)
        do {
            // 只取当天这一行：旧实现为改一行而 fetch 全表 60~118 行。
            let descriptor = FetchDescriptor<DailyMetrics>(
                predicate: #Predicate { $0.dayKey == key }
            )
            guard let row = try context.fetch(descriptor).first else {
                appLog(.warning, "Sync", "今日刷新：本地尚无 \(key) 行，跳过（等下次同步建行）")
                return
            }
            var changed = false
            if let steps, row.steps != steps {
                row.steps = steps
                changed = true
            }
            if let ring {
                row.activeEnergy = ring.activeEnergyKcal
                row.exerciseMinutes = ring.exerciseMinutes
                row.standMinutes = ring.standHours * 60
                row.activeEnergyGoal = ring.activeGoalKcal
                row.exerciseGoalMinutes = ring.exerciseGoalMinutes
                row.standGoalHours = ring.standGoalHours
                changed = true
            }
            // 数值没变就不写库、不重算：回前台本身不该产生一轮全量评分。
            guard changed else { return }
            row.updatedAt = .now
            try context.save()
            appLog(
                .info, "Sync",
                "今日刷新 \(key): 步数=\(row.steps.map { Int($0.rounded()) }.map(String.init) ?? "nil") "
                + "能量=\(Int(row.activeEnergy ?? 0)) 卡 锻炼=\(Int(row.exerciseMinutes ?? 0)) 分 "
                + "站立=\(Int((row.standMinutes ?? 0) / 60)) 小时"
            )
            try await ScoreStore.recomputeAll(in: context, calendar: calendar)
        } catch {
            appLog(.error, "Sync", "今日刷新失败: \(error.localizedDescription)")
        }
    }

    /// 授权完成后补一次对账：把授权前攒下的打卡写回健康 App。
    func reconcileWaterAfterAuthorization() async {
        do {
            try WaterMerge.merge(into: context, calendar: calendar)
        } catch {
            WaterSyncStatus.set("本地汇总失败：\(error.localizedDescription)")
        }
        await reconcileWater()
    }

    /// 设置页「立即对账」：不重读全部健康指标，只做本地合并 + 喝水双向对账 + 重算评分。
    func reconcileWaterNow() async {
        do {
            try WaterMerge.merge(into: context, calendar: calendar)
            await reconcileWater()
            try await ScoreStore.recomputeAll(in: context, calendar: calendar)
        } catch {
            WaterSyncStatus.set("喝水对账失败：\(error.localizedDescription)")
        }
    }

    /// 健康 App 侧喝水数据变化时的轻量刷新：只重读近 3 天饮食/饮水，
    /// 再合并本地打卡、全量对账、重算评分。窗口内被删掉的外部记录会同步清空，
    /// 避免健康 App 里撤销一笔水之后本 App 还留着旧值。
    func syncNutritionOnly(days: Int = 3) async throws {
        let perfToken = PerformanceTrace.shared.begin("同步 · 仅营养 \(days) 天", category: .sync)
        defer { PerformanceTrace.shared.end(perfToken) }
        let nutrition = try await service.fetchNutrition(days: days, calendar: calendar)
        let today = DayKey.startOfDay(.now, calendar: calendar)
        var windowKeys: Set<String> = []
        for index in 0..<days {
            let date = DayKey.addingDays(-index, to: today, calendar: calendar)
            windowKeys.insert(DayKey.key(for: date, calendar: calendar))
        }

        let rows = try context.fetch(FetchDescriptor<DailyMetrics>())
        // 同上：重复 dayKey 不能 trap，取 updatedAt 较新的行继续合并。
        var rowsByKey = Dictionary(rows.map { ($0.dayKey, $0) }) { current, incoming in
            incoming.updatedAt >= current.updatedAt ? incoming : current
        }
        for key in windowKeys {
            let row: DailyMetrics
            if let existing = rowsByKey[key] {
                row = existing
            } else {
                let date = DayKey.date(from: key, calendar: calendar) ?? today
                row = DailyMetrics(dayKey: key, date: date)
                context.insert(row)
                rowsByKey[key] = row
            }
            let day = nutrition[key]
            row.externalWaterMl = day?.externalWaterMl
            // 下面 7 项写入的是「健康 App 纯外部量」，不是上一轮的合并总量。
            // WaterMerge 会按「存储值 − 上一轮本地 meal 量 + 本轮本地 meal 量」重算，
            // 所以必须先清掉上一轮本地快照，否则外部量会被再扣一次，把本 App 食物打卡
            // 的热量抵消成 0（行动页饮食卡因此一直显示「—」）。
            row.clearLocalMealSnapshot()
            row.dietaryEnergyKcal = day?.energyKcal
            row.dietaryCarbsG = day?.carbsG
            row.dietaryProteinG = day?.proteinG
            row.dietaryFatG = day?.fatG
            row.dietaryFiberG = day?.fiberG
            row.dietarySugarG = day?.sugarG
            row.dietarySodiumMg = day?.sodiumMg
            row.externalCaffeineMg = day?.caffeineMg
            if day?.hasData == true {
                row.sourceFlags |= MetricSource.nutrition.rawValue
            } else {
                row.sourceFlags &= ~MetricSource.nutrition.rawValue
            }
            row.updatedAt = .now
        }
        try context.save()
        try WaterMerge.merge(into: context, calendar: calendar)
        await reconcileWater()
        try await ScoreStore.recomputeAll(in: context, calendar: calendar)
    }

    private func reconcileWater() async {
        var failure: String?
        do {
            let records = try WaterMerge.localRecords(in: context)
            let water = records.filter { $0.kind == SyncableCheckInKind.water.rawValue }
            let caffeine = records.filter { $0.kind == SyncableCheckInKind.caffeine.rawValue }
            let waterPlan = try await service.reconcileWater(localRecords: water)
            let caffeinePlan = try await service.reconcileCaffeine(localRecords: caffeine)
            var summary = "喝水：\(waterPlan.summary) · 咖啡因：\(caffeinePlan.summary)"

            // 膳食与喝水 / 咖啡因独立对账。这里原先是 try?：无写权限时静默跳过，
            // 本地已落库却没写回健康 App，用户看不到分叉。改为显式捕获并在状态里暴露失败。
            do {
                let mealPlan = try await service.reconcileMeals(
                    localRecords: WaterMerge.mealRecords(in: context)
                )
                summary += " · 膳食：\(mealPlan.summary)"
            } catch {
                failure = "膳食对账失败：\(error.localizedDescription)"
            }

            WaterSyncStatus.set(failure.map { "\(summary) · \($0)" } ?? summary)
        } catch let error as HealthKitError where error.isWriteAuthorizationRequired {
            let message = error.localizedDescription
            failure = message
            WaterSyncStatus.set(message)
        } catch {
            let message = "喝水对账失败：\(error.localizedDescription)"
            failure = message
            WaterSyncStatus.set(message)
        }

        // 统一收口：有失败就标记待补做（下次任一同步入口重试），全部成功才清除告警。
        if let failure {
            markReconcilePending(failure)
        } else {
            clearReconcilePending()
        }
    }
}

extension HealthKitError {
    /// 写权限缺失是可预期的降级，不该被当成同步整体失败。
    var isWriteAuthorizationRequired: Bool {
        if case .writeAuthorizationRequired = self { return true }
        return false
    }
}
