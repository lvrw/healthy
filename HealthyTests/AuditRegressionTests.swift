import Foundation
import Testing

/// 代码审查报告 `.design/AUDIT_REPORT.md`「测试盲区」四项 + 手表 P0-1 补写队列的回归测试。
///
/// 可测性边界（由 `Scripts/gen_xcodeproj.py` 的 TEST_SHARED_PREFIXES 决定）：
/// - 真测业务纯函数：DayKey / Baseline / MealNoteParts / WaterSyncReconciler 均已编入测试包；
/// - 契约测试：`TodayView.loadBriefingIfNeeded`（View 私有方法）、
///   `ActionCheckInSheet.combinedTime`（View 私有方法）、
///   `WaterMerge / SyncCoordinator / ScoreStore`（Healthy/Sync/ 未共享且依赖 SwiftData）、
///   `WaterShared / AppEnvironment.drainPendingWater`（HealthyWatch/ 未共享且 saveCup 硬依赖 HealthKit，
///   无法注入失败）均无法在不改业务源码的前提下直测。相关用例以测试内辅助函数复刻**修复后的正确语义**，
///   并在注释与交付说明中给出需要业务方暴露的纯函数接口。
struct AuditRegressionTests {
    // MARK: - 测试辅助

    private func calendar(_ identifier: String) -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: identifier)!
        return value
    }

    private func dailySnapshot(_ dayOffset: Int, from today: Date, calendar: Calendar) -> DailySnapshot {
        let date = DayKey.addingDays(dayOffset, to: today, calendar: calendar)
        return DailySnapshot(
            dayKey: DayKey.key(for: date, calendar: calendar),
            date: date,
            hrvSDNN: 45,
            restingHR: 60
        )
    }

    // MARK: - 盲区 1：晨报自动生成状态机（P1-7）

    /// 契约：修复后只有真正发起 generate 才消耗一次性令牌；数据未就绪 / 基线不足时不消耗，
    /// 同一 dayKey 已尝试过则等待，次日新 dayKey 才允许重新尝试。
    /// 对应 TodayView.swift:923-943 —— 现状是先置 didAttemptAutoGenerate=true 再做 guard，
    /// 导致冷启动基线不足时本次会话永不重试。
    private enum BriefingGateContract {
        struct Input: Sendable {
            var hasReportForToday: Bool
            var isConfigured: Bool
            var hasTodayScore: Bool
            var baselineDays: Int
            var attemptedDayKey: String?
            var todayKey: String
        }

        enum Outcome: Equatable {
            case hold
            case showExisting
            case generate
        }

        static func decide(_ input: Input) -> Outcome {
            if input.hasReportForToday { return .showExisting }
            guard input.isConfigured, input.hasTodayScore, input.baselineDays >= 3 else { return .hold }
            if input.attemptedDayKey == input.todayKey { return .hold }
            return .generate
        }
    }

    @Test("真测依赖：基线 2 天低于 3 天门控，基线 3 天达标")
    func baselineDaysGate() {
        let cal = calendar("Asia/Shanghai")
        let today = cal.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 9))!
        let todaySnapshot = dailySnapshot(0, from: today, calendar: cal)
        let twoDays = [-2, -1].map { dailySnapshot($0, from: today, calendar: cal) }
        let threeDays = [-3, -2, -1].map { dailySnapshot($0, from: today, calendar: cal) }

        let short = Baseline.compute(history: twoDays, today: todaySnapshot, calendar: cal)
        let enough = Baseline.compute(history: threeDays, today: todaySnapshot, calendar: cal)
        #expect(short.baselineDays == 2)
        #expect(short.baselineDays < 3)
        #expect(enough.baselineDays == 3)
        #expect(enough.baselineDays >= 3)
    }

    @Test("契约：数据未就绪时不消耗一次性令牌")
    func briefingGateHoldsWhenDataNotReady() {
        let input = BriefingGateContract.Input(
            hasReportForToday: false,
            isConfigured: true,
            hasTodayScore: false,
            baselineDays: 0,
            attemptedDayKey: nil,
            todayKey: "2026-11-20"
        )
        #expect(BriefingGateContract.decide(input) == .hold)
        // 令牌未消耗：条件满足后同一天仍可生成。
        var ready = input
        ready.hasTodayScore = true
        ready.baselineDays = 3
        #expect(BriefingGateContract.decide(ready) == .generate)
    }

    @Test("契约：基线不足 3 天不生成，且失败后当日不重复尝试、次日可重试")
    func briefingGateRetriesAcrossDays() {
        let key = "2026-11-20"
        let base = BriefingGateContract.Input(
            hasReportForToday: false,
            isConfigured: true,
            hasTodayScore: true,
            baselineDays: 2,
            attemptedDayKey: nil,
            todayKey: key
        )
        #expect(BriefingGateContract.decide(base) == .hold)

        var ready = base
        ready.baselineDays = 3
        #expect(BriefingGateContract.decide(ready) == .generate)

        // 生成失败后令牌已置位：同一天不再自动重试（改为手动重试入口）。
        var attempted = ready
        attempted.attemptedDayKey = key
        #expect(BriefingGateContract.decide(attempted) == .hold)

        // 跨天后 dayKey 变化，即使令牌仍置位也应允许自动生成。
        var nextDay = attempted
        nextDay.todayKey = "2026-11-21"
        #expect(BriefingGateContract.decide(nextDay) == .generate)
    }

    @Test("契约：已有当日报告时展示状态，不重复生成")
    func briefingGateSkipsExistingReport() {
        let input = BriefingGateContract.Input(
            hasReportForToday: true,
            isConfigured: true,
            hasTodayScore: true,
            baselineDays: 10,
            attemptedDayKey: nil,
            todayKey: "2026-11-20"
        )
        #expect(BriefingGateContract.decide(input) == .showExisting)
    }

    // MARK: - 盲区 2：DayKey 跨时区 / 夏令时 + 跨天写入（P1-6 / P1-8）

    @Test("真测：同一绝对时刻在不同时区落到不同 dayKey")
    func dayKeyDependsOnCalendarTimeZone() {
        let utc = calendar("UTC")
        let shanghai = calendar("Asia/Shanghai")
        let losAngeles = calendar("America/Los_Angeles")
        // UTC 2026-03-08 06:30：上海 14:30 当日，洛杉矶仍在 PST（3-07 22:30，DST 尚未开始）。
        let instant = utc.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 6, minute: 30))!
        #expect(DayKey.key(for: instant, calendar: utc) == "2026-03-08")
        #expect(DayKey.key(for: instant, calendar: shanghai) == "2026-03-08")
        #expect(DayKey.key(for: instant, calendar: losAngeles) == "2026-03-07")
    }

    @Test("真测：夏令时切换前后 dayKey 连续，key/date 往返稳定")
    func dayKeySurvivesDSTAndRoundTrips() {
        let newYork = calendar("America/New_York")
        let days = [7, 8, 9].map {
            newYork.date(from: DateComponents(year: 2026, month: 3, day: $0, hour: 12))!
        }
        let keys = days.map { DayKey.key(for: $0, calendar: newYork) }
        #expect(keys == ["2026-03-07", "2026-03-08", "2026-03-09"])

        for identifier in ["UTC", "Asia/Shanghai", "America/New_York", "Pacific/Auckland"] {
            let cal = calendar(identifier)
            let date = cal.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 23, minute: 59))!
            let key = DayKey.key(for: date, calendar: cal)
            guard let restored = DayKey.date(from: key, calendar: cal) else {
                #expect(Bool(false), "\(identifier) 的 dayKey 无法解析：\(key)")
                continue
            }
            #expect(DayKey.key(for: restored, calendar: cal) == key)
        }
    }

    /// 复刻 ActionCheckInSheet.swift:610-622 `combinedTime()` 的语义：
    /// 取所选日期的年/月/日 + 输入时刻的时/分，秒清零。
    /// 对应 P1-8（FAB 记录写死 .now）与 P1-6（首页取最大 dayKey 而非当日 key）。
    private func combinedTimeUnderTest(selectedDate: Date, entryTime: Date, calendar: Calendar) -> Date? {
        let day = calendar.dateComponents([.year, .month, .day], from: selectedDate)
        let time = calendar.dateComponents([.hour, .minute], from: entryTime)
        var parts = DateComponents()
        parts.year = day.year
        parts.month = day.month
        parts.day = day.day
        parts.hour = time.hour
        parts.minute = time.minute
        parts.second = 0
        return calendar.date(from: parts)
    }

    @Test("契约：跨天写入时 dayKey 归属所选历史日期，跨午夜时刻不滚到次日")
    func combinedTimeStaysOnSelectedDay() {
        let cal = calendar("Asia/Shanghai")
        let selected = cal.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 9))!
        let lateNight = cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 30))!
        let afterMidnight = cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 0, minute: 5))!

        let late = combinedTimeUnderTest(selectedDate: selected, entryTime: lateNight, calendar: cal)
        let early = combinedTimeUnderTest(selectedDate: selected, entryTime: afterMidnight, calendar: cal)
        guard let late, let early else {
            #expect(Bool(false), "所选日期与时刻无法组合")
            return
        }
        #expect(DayKey.key(for: late, calendar: cal) == "2026-11-10")
        #expect(DayKey.key(for: early, calendar: cal) == "2026-11-10")
        let lateParts = cal.dateComponents([.hour, .minute, .second], from: late)
        #expect(lateParts.hour == 23 && lateParts.minute == 30 && lateParts.second == 0)
        let earlyParts = cal.dateComponents([.hour, .minute, .second], from: early)
        #expect(earlyParts.hour == 0 && earlyParts.minute == 5 && earlyParts.second == 0)
    }

    // MARK: - 盲区 3：MealNoteParts 往返与脏数据（FoodModels.swift:220-241）

    private func mealItem(_ name: String, amount: Double, unit: String) -> MealItem {
        MealItem(name: name, portionAmount: amount, portionUnit: unit, perPortion: .zero)
    }

    @Test("真测：compose 保留每项名称与份量，split 后核心名称不丢失")
    func mealNoteComposeSplitRoundTrip() {
        let note = MealNoteParts.compose([
            mealItem("米饭", amount: 150, unit: "g"),
            mealItem("可乐", amount: 330, unit: "ml"),
        ])
        #expect(note == "米饭 150g、可乐 330ml")
        guard let note else { return }
        let split = MealNoteParts.splitTitleAndRemark(note)
        #expect(split.title == note)
        #expect(split.remark == nil)
    }

    @Test("真测：空列表返回 nil，空名称项被过滤，超长文本不截断")
    func mealNoteComposeEdgeCases() {
        #expect(MealNoteParts.compose([]) == nil)
        #expect(MealNoteParts.compose([mealItem("   ", amount: 100, unit: "g")]) == nil)

        let longName = String(repeating: "米", count: 600)
        let note = MealNoteParts.compose([mealItem(longName, amount: 200, unit: "g")])
        #expect(note == longName + " 200g")
        guard let note else { return }
        #expect(MealNoteParts.splitTitleAndRemark(note).title == note)
    }

    @Test("真测：缺 remark 时返回 nil，不做无意义拆分")
    func mealNoteSplitWithoutRemark() {
        #expect(MealNoteParts.splitTitleAndRemark(nil) == ("", nil))
        #expect(MealNoteParts.splitTitleAndRemark("") == ("", nil))
        #expect(MealNoteParts.splitTitleAndRemark("米饭 150g") == ("米饭 150g", nil))
    }

    @Test("真测：脏数据按首个全角分号拆分，标题为空时回退为备注")
    func mealNoteSplitDirtyData() {
        #expect(MealNoteParts.splitTitleAndRemark("少油；米饭 150g").title == "米饭 150g")
        #expect(MealNoteParts.splitTitleAndRemark("少油；米饭 150g").remark == "少油")
        // maxSplits=1：后续分号留在标题里。
        #expect(MealNoteParts.splitTitleAndRemark("少油；米饭 150g；多加辣").title == "米饭 150g；多加辣")
        // 标题侧为空 → 用备注当标题，不产生空白行。
        #expect(MealNoteParts.splitTitleAndRemark("少油；") == ("少油", nil))
        #expect(MealNoteParts.splitTitleAndRemark("；") == ("", nil))
        // 两侧空白被裁剪。
        let trimmed = MealNoteParts.splitTitleAndRemark("  少油  ；  米饭 150g  ")
        #expect(trimmed.title == "米饭 150g")
        #expect(trimmed.remark == "少油")
    }

    // MARK: - 盲区 4：并发写与幂等（P1-5）

    private func waterRecord(_ id: String, amount: Double = 250) -> WaterSyncRecord {
        WaterSyncRecord(syncID: id, amountMl: amount, date: baseDate)
    }

    private func waterSample(
        _ id: String,
        uuid: String,
        amount: Double = 250,
        syncVersion: Int = 1
    ) -> WaterSyncSample {
        WaterSyncSample(syncID: id, amountMl: amount, date: baseDate, uuid: uuid, syncVersion: syncVersion)
    }

    private var baseDate: Date {
        calendar("Asia/Shanghai").date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 9))!
    }

    @Test("真测：同一 syncID 并发双写只保留一份，重复样本进入删除计划")
    func concurrentPushKeepsOneSample() {
        let plan = WaterSyncReconciler.reconcile(
            local: [waterRecord("a")],
            remote: [waterSample("a", uuid: "u1"), waterSample("a", uuid: "u2")]
        )
        #expect(plan.toSave.isEmpty)
        #expect(plan.toDelete.map(\.uuid) == ["u1"])
        #expect(plan.duplicateCount == 1)
        #expect(plan.unchangedCount == 1)
    }

    @Test("真测：乱序写入的对账计划结果一致")
    func outOfOrderRemoteProducesSamePlan() {
        let local = [waterRecord("a"), waterRecord("b", amount: 500)]
        let remote = [
            waterSample("a", uuid: "u1"),
            waterSample("missing", uuid: "u9"),
            waterSample("a", uuid: "u2"),
            waterSample("b", uuid: "u3", amount: 500),
        ]
        let ordered = WaterSyncReconciler.reconcile(local: local, remote: remote)
        let shuffled = WaterSyncReconciler.reconcile(local: local, remote: Array(remote.reversed()))
        #expect(Set(ordered.toDelete.map(\.uuid)) == Set(shuffled.toDelete.map(\.uuid)))
        #expect(ordered.toSave.map(\.syncID).sorted() == shuffled.toSave.map(\.syncID).sorted())
        #expect(ordered.unchangedCount == shuffled.unchangedCount)
        #expect(ordered.duplicateCount == shuffled.duplicateCount)
    }

    @Test("真测：重复 syncID 的本地记录不崩溃，应用计划后二次对账幂等")
    func duplicateSyncIDIsIdempotent() {
        let local = [
            waterRecord("a"),
            waterRecord("a"),
            waterRecord("b", amount: 500),
        ]
        let first = WaterSyncReconciler.reconcile(local: local, remote: [])
        // WaterMerge.swift:197 等处用 uniqueKeysWithValues 遇重复键会 trap；
        // 这里验证对账层使用 uniquingKeysWith 不会崩溃。但注意它仍按原始 local 逐条补写，
        // 重复 syncID 会生成两条 toSave —— 业务层仍需保证写入前 dayKey/syncID 唯一。
        #expect(first.toSave.map(\.syncID).sorted() == ["a", "a", "b"])

        let applied = first.toSave.map {
            waterSample($0.syncID, uuid: "uuid-\($0.syncID)", amount: $0.amountMl)
        }
        let second = WaterSyncReconciler.reconcile(local: [local[0], local[2]], remote: applied)
        #expect(second.isEmpty)
        #expect(second.unchangedCount == 2)
    }

    @Test("真测：本地已删除时同 syncID 的多份样本全部清理且 UUID 唯一")
    func orphanSamplesDedupedAsUUIDs() {
        let plan = WaterSyncReconciler.reconcile(
            local: [],
            remote: [
                waterSample("gone", uuid: "u1"),
                waterSample("gone", uuid: "u1"),
                waterSample("gone", uuid: "u2"),
            ]
        )
        #expect(plan.toSave.isEmpty)
        #expect(Set(plan.toDelete.map(\.uuid)) == ["u1", "u2"])
        #expect(plan.toDelete.count == Set(plan.toDelete.map(\.uuid)).count)
    }

    // MARK: - 手表 P0-1：补写队列失败保留与幂等

    /// 契约：复刻修复后的队列语义 —— WaterShared.swift:25-39 只读取快照、成功后按 id 删除；
    /// AppEnvironment.swift:65-79 逐条 do/catch，saveCup 失败保留 id 且不中断后续项目。
    /// 手表源码不在测试包、saveCup 硬依赖 HKHealthStore 无法注入失败，故为契约测试。
    private struct PendingQueueContract {
        private(set) var ids: [String]
        /// 模拟 HealthKit：按 syncIdentifier 去重后的样本集合（重复 save 仍是一条）。
        private(set) var savedSyncIDs: Set<String> = []

        mutating func drain(failingIDs: Set<String>) {
            let snapshot = ids // 只读快照：绝不在循环前清空队列
            for id in snapshot {
                guard !failingIDs.contains(id) else { continue } // saveCup 抛错 → 保留 id
                savedSyncIDs.insert(id) // 同一 syncIdentifier 合并为一条样本
                ids.removeAll { $0 == id } // 只有写入成功才按 id 移除
            }
        }

        /// 模拟扩展已写入、主 App 又用同一 syncId 补写：HealthKit 合并后仍是一条。
        mutating func saveFromExtension(syncID: String) {
            savedSyncIDs.insert(syncID)
        }
    }

    @Test("契约(P0-1)：saveCup 失败时 id 留在队列，后续项目照常补写")
    func watchPendingSurvivesSaveFailure() {
        var queue = PendingQueueContract(ids: ["cup-1", "cup-2"])
        queue.drain(failingIDs: ["cup-1"])
        #expect(queue.ids == ["cup-1"]) // 失败的没丢，下次启动可重试
        #expect(queue.savedSyncIDs == ["cup-2"]) // 成功的已写入并移除
    }

    @Test("契约(P0-1)：重试成功后按 id 移除，同一 syncIdentifier 幂等只计一杯")
    func watchPendingRetryIsIdempotent() {
        var queue = PendingQueueContract(ids: ["cup-1"])
        queue.drain(failingIDs: ["cup-1"])
        #expect(queue.ids == ["cup-1"])
        #expect(queue.savedSyncIDs.isEmpty)

        queue.drain(failingIDs: []) // 下次启动 / refresh 重试
        #expect(queue.ids.isEmpty)
        #expect(queue.savedSyncIDs == ["cup-1"])

        queue.saveFromExtension(syncID: "cup-1") // 扩展与主 App 都写同一 id
        #expect(queue.savedSyncIDs.count == 1) // HealthKit 合并，只计一杯水
    }
}
