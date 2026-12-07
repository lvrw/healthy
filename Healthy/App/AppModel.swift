import Foundation
import HealthKit
import SwiftData

@MainActor
@Observable
final class AppModel {
    enum SyncPhase: Equatable {
        case idle
        case syncing
        case done(Int)
        case failed(String)
    }

    var phase: SyncPhase = .idle
    private let coordinator: SyncCoordinator
    /// 派生任务（通知摘要、水印对账等）需要主线程读 SwiftData 快照。
    private let context: ModelContext
    /// 前台观察喝水数据变化的任务；HealthKit 变化回调只在 App 运行期间投递。
    private var waterObservationTask: Task<Void, Never>?
    /// 观察回调节流：本 App 自己写回也会触发回调，避免刚写完又立刻跑一轮同步。
    private var lastWaterChangeSyncAt: Date = .distantPast
    /// 今日步数轻量刷新的节流：回前台 / 激活时最多 30 秒查一次，避免频繁打 HealthKit。
    private var lastStepRefreshAt: Date = .distantPast

    init(context: ModelContext, calendar: Calendar = .current) {
        self.context = context
        coordinator = SyncCoordinator(context: context, calendar: calendar)
    }

    func requestHealthAuthorization() async {
        phase = .idle
        do {
            _ = try await coordinator.requestAuthorization()
        } catch {
            appLog(.error, "Auth", "健康数据授权失败: \(error.localizedDescription)")
            phase = .failed(error.localizedDescription)
        }
    }

    /// 带结果反馈的授权请求，供设置页展示：
    /// - 系统判定无需再次请求（.unnecessary）时不弹窗，提示去系统设置检查；
    /// - 需要请求时弹出系统授权界面并返回结果。
    func requestHealthAuthorizationWithFeedback() async -> (ok: Bool, message: String) {
        guard HKHealthStore.isHealthDataAvailable() else {
            return (false, "这台设备不支持健康数据。")
        }
        do {
            let status = await HealthKitService().authorizationRequestStatus()
            let storedAuth = UserDefaults.standard.integer(forKey: SyncCoordinator.authVersionKey)
            // 新增写入类型（碳水 / 蛋白质 / 脂肪）时读权限没变，
            // getRequestStatusForAuthorization 仍会返回 .unnecessary；
            // 此时必须按授权版本继续请求，否则新类型永远停在 notDetermined。
            if status == .unnecessary && storedAuth >= SyncCoordinator.currentAuthVersion {
                return (true, "之前已完成授权。如果数据一直是空的，请到系统「设置 → 隐私与安全性 → 健康」检查本 App 的读取权限，或直接重新同步。")
            }
            _ = try await coordinator.requestAuthorization()
            UserDefaults.standard.set(
                SyncCoordinator.currentAuthVersion,
                forKey: SyncCoordinator.authVersionKey
            )
            // 授权刚拿到写权限时，把之前攒下的喝水打卡补写回健康 App。
            await coordinator.reconcileWaterAfterAuthorization()
            return (true, "授权完成。可以点击下方「立刻同步」读取健康数据，喝水 / 咖啡因及饮品营养记录会双向同步。")
        } catch {
            appLog(.error, "Auth", "授权请求（设置页）失败: \(error.localizedDescription)")
            return (false, error.localizedDescription)
        }
    }

    /// 回前台 / 激活时先走轻量刷新（步数 + 健身三环合并成一次读写），不受整体同步的 10 分钟节流限制。
    func refreshTodayStepsIfNeeded() async {
        guard Date.now.timeIntervalSince(lastStepRefreshAt) >= 30 else { return }
        lastStepRefreshAt = .now
        await coordinator.refreshTodaySnapshot()
    }

    /// O2：消费主屏小组件「+250ml」按钮排队的饮水打卡。
    /// 只落 SwiftData（syncID = 队列 id，天然幂等：重复消费按 syncID 跳过）；
    /// 写回健康 App 由随后的 sync 对账统一完成。队列 id 在打卡成功落库后才移除，
    /// 中途退出也不会丢点按。
    func drainWidgetWaterQueue() async {
        let pending = WidgetWaterData.pending()
        guard !pending.isEmpty else { return }
        var inserted = 0
        for item in pending {
            // 宏展开需要简单的局部捕获变量，直接在谓词里引用 item 会推断失败。
            let pendingSyncID = item.id
            let existing = (try? context.fetchCount(
                FetchDescriptor<ActionCheckIn>(predicate: #Predicate { $0.syncID == pendingSyncID })
            )) ?? 0
            guard existing == 0 else {
                WidgetWaterData.removePending(id: item.id)
                continue
            }
            context.insert(ActionCheckIn(
                dayKey: DayKey.key(for: item.date),
                kindRaw: SyncableCheckInKind.water.rawValue,
                amount: item.amountMl,
                syncID: item.id,
                createdAt: item.date
            ))
            WidgetWaterData.removePending(id: item.id)
            inserted += 1
        }
        guard inserted > 0 else { return }
        try? context.save()
        appLog(.info, "Sync", "小组件饮水打卡入账 \(inserted) 条")
        // 立即合并进当日总量并重算评分；写回健康 App 交给随后的同步对账。
        await WaterCheckInSync.refresh(context: context)
    }

    func syncIfNeeded() async {
        // O2：先把小组件排队的饮水打卡落库，无论本轮同步是否被节流跳过都要消费队列。
        await drainWidgetWaterQueue()
        await refreshTodayStepsIfNeeded()
        let storedAuth = UserDefaults.standard.integer(forKey: SyncCoordinator.authVersionKey)
        if storedAuth < SyncCoordinator.currentAuthVersion {
            _ = try? await coordinator.requestAuthorization()
            UserDefaults.standard.set(SyncCoordinator.currentAuthVersion, forKey: SyncCoordinator.authVersionKey)
        }
        let stored = UserDefaults.standard.integer(forKey: SyncCoordinator.schemaVersionKey)
        if stored < SyncCoordinator.currentSchemaVersion {
            await upgradeSchema()
            startWaterObservation()
            return
        }
        guard coordinator.shouldSyncOnActivate() else {
            startWaterObservation()
            return
        }
        await sync()
        startWaterObservation()
    }

    /// 前台观察健康 App / 第三方写入的喝水量变化，触发轻量饮食同步。
    /// 不注册后台投递（避免引入 UIBackgroundModes），App 未运行期间的变化
    /// 由下次启动/回前台、手动同步或全量同步补齐。
    func startWaterObservation() {
        guard waterObservationTask == nil else { return }
        let service = HealthKitService()
        waterObservationTask = Task { [weak self] in
            let stream = await service.waterChangeStream()
            for await _ in stream {
                guard let self, !Task.isCancelled else { return }
                await self.syncFromWaterChange()
            }
        }
    }

    private func syncFromWaterChange() async {
        // 本 App 自己写回健康 App 也会投递观察回调。那一笔已经由打卡链完成
        // 本地合并与重算，再跑一遍 syncNutritionOnly 会白占主线程 ~800ms，
        // 正好压在打卡页水杯动画上。自写回后的回调直接跳过。
        if WaterSyncStatus.isRecentSelfWrite() {
            appLog(.debug, "Sync", "喝水观察回调来自本 App 写回，跳过重复同步")
            return
        }
        let gap = Date.now.timeIntervalSince(lastWaterChangeSyncAt)
        guard gap >= 30 else {
            appLog(.debug, "Sync", "喝水观察回调被节流，距上次 \(Int(gap))s")
            return
        }
        lastWaterChangeSyncAt = .now
        guard phase != .syncing else { return }
        phase = .syncing
        appLog(.info, "Sync", "喝水变化触发轻量同步（只重读营养/饮水，不含步数）")
        do {
            try await coordinator.syncNutritionOnly()
            phase = .done(0)
        } catch {
            appLog(.error, "Sync", "轻量同步失败: \(error.localizedDescription)")
            phase = .failed(error.localizedDescription)
        }
    }

    func upgradeSchema() async {
        guard phase != .syncing else { return }
        phase = .syncing
        do {
            _ = try await coordinator.requestAuthorization()
            let inserted = try await coordinator.sync(reason: .fullBackfill)
            phase = .done(inserted)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func sync() async {
        guard phase != .syncing else { return }
        phase = .syncing
        appLog(.info, "Sync", "触发常规同步")
        do {
            let inserted = try await coordinator.sync(reason: .launch)
            phase = .done(inserted)
        } catch {
            appLog(.error, "Sync", "常规同步失败: \(error.localizedDescription)")
            phase = .failed(error.localizedDescription)
        }
        // 同步完成后用最新数据刷新本地通知内容（开关关闭时内部为空操作）。
        await refreshBriefingNotifications()
    }

    /// O1 晨报 / 晚间回顾通知：进入前台与同步完成后重排，正文用最近可得数据。
    /// 开关关闭（默认）时直接返回，不触碰通知中心。
    func refreshBriefingNotifications() async {
        guard UserDefaults.standard.bool(forKey: LocalNotificationScheduler.enabledDefaultsKey) else { return }
        let facts = BriefingNotificationFactsLoader.load(context: context)
        await LocalNotificationScheduler.shared.reschedule(facts: facts)
    }

    /// 下拉刷新统一入口：iOS 标准样式下只负责执行页面各自的刷新动作。
    /// 视觉（原生 spinner）与手势全部交给系统 `.refreshable`，
    /// 不再维护自定义状态、自定义圈或任何自定义震动。
    /// - Parameter work: 页面自定义的刷新逻辑（如首页还要刷新此刻状态 / 日内压力）。
    @MainActor
    func pullToRefresh(work: @MainActor @escaping () async -> Void) async {
        await work()
    }

    /// 设置页手动触发喝水双向对账（补写 / 去重 / 清理孤儿）。
    func reconcileWaterNow() async {
        await coordinator.reconcileWaterNow()
    }

    func resyncAll() async {
        guard phase != .syncing else { return }
        phase = .syncing
        appLog(.info, "Sync", "触发全量同步（118 天）")
        do {
            let inserted = try await coordinator.sync(reason: .manual)
            phase = .done(inserted)
        } catch {
            appLog(.error, "Sync", "全量同步失败: \(error.localizedDescription)")
            phase = .failed(error.localizedDescription)
        }
    }
}

/// O1：从 SwiftData 取「最近一次同步完成」的那天，组装通知文案的输入快照。
/// 只在本文件 / App target 使用（SwiftData @Model 不可进测试包），
/// 后续文案生成是纯函数（BriefingNotification.content），已单独单测。
@MainActor
enum BriefingNotificationFactsLoader {
    static func load(context: ModelContext) -> BriefingNotification.Facts {
        let metrics = (try? context.fetch(
            FetchDescriptor<DailyMetrics>(sortBy: [SortDescriptor(\.date)])
        )) ?? []
        let scores = (try? context.fetch(FetchDescriptor<DailyScore>())) ?? []
        // 按日期升序排，最后一条即最近可得的一天（可能是今天的不完整快照，
        // 也可能是昨天或更早——口径由 BriefingNotification.content 诚实标注）。
        guard let latest = metrics.last else { return BriefingNotification.Facts() }
        let score = scores.first { $0.dayKey == latest.dayKey }
        return BriefingNotification.Facts(
            dayKey: latest.dayKey,
            readiness: score?.readiness,
            stress: score?.stress,
            sleepHours: latest.sleepTotalH,
            waterMl: latest.waterTotalMl
        )
    }
}
