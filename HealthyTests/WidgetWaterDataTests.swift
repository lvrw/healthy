import Foundation
import Testing

/// O2：主 App 与 iPhone 小组件共享的 App Group 数据层（快照 + 打卡队列）。
/// 用独立的 UserDefaults suite 模拟 App Group；Swift Testing 并行执行用例，
/// 每个用例分配唯一的 suite 名，避免互相污染。
struct WidgetWaterDataTests {
    /// 返回 (defaults, suite)，用例结束时用 defer 清理自己的 suite。
    private func makeDefaults() -> (defaults: UserDefaults, suite: String) {
        let suite = "WidgetWaterDataTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    // MARK: - 今日快照

    @Test func storeAndReadSnapshotRoundTrip() {
        let (defaults, suite) = makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        WidgetWaterData.store(todayMl: 850, targetMl: 1500, defaults: defaults)
        let snapshot = WidgetWaterData.readSnapshot(defaults: defaults)
        #expect(snapshot == WidgetWaterData.Snapshot(todayMl: 850, targetMl: 1500))
    }

    @Test func snapshotAllowsNilTodayForNoWaterYet() {
        let (defaults, suite) = makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        WidgetWaterData.store(todayMl: nil, targetMl: 1500, defaults: defaults)
        let snapshot = WidgetWaterData.readSnapshot(defaults: defaults)
        // 目标有效、当天还没喝水：todayMl 为 nil，小组件按 0/目标 展示，不算占位。
        #expect(snapshot?.todayMl == nil)
        #expect(snapshot?.targetMl == 1500)
    }

    @Test func readSnapshotReturnsNilWhenAppNeverWrote() {
        let (defaults, suite) = makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        #expect(WidgetWaterData.readSnapshot(defaults: defaults) == nil)
    }

    // MARK: - 打卡队列

    @Test func enqueueAndDrainRoundTrip() {
        let (defaults, suite) = makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let item = WidgetWaterData.enqueuePending(amountMl: 250, date: .now, id: "w1", defaults: defaults)
        #expect(item?.id == "w1")
        #expect(item?.amountMl == 250)
        #expect(WidgetWaterData.pending(defaults: defaults).map(\.id) == ["w1"])
        WidgetWaterData.removePending(id: "w1", defaults: defaults)
        #expect(WidgetWaterData.pending(defaults: defaults).isEmpty)
    }

    @Test func removePendingKeepsOtherEntries() {
        let (defaults, suite) = makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        _ = WidgetWaterData.enqueuePending(id: "a", defaults: defaults)
        _ = WidgetWaterData.enqueuePending(id: "b", defaults: defaults)
        WidgetWaterData.removePending(id: "a", defaults: defaults)
        #expect(WidgetWaterData.pending(defaults: defaults).map(\.id) == ["b"])
    }

    @Test func enqueueRejectsNonPositiveAmount() {
        let (defaults, suite) = makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        #expect(WidgetWaterData.enqueuePending(amountMl: 0, defaults: defaults) == nil)
        #expect(WidgetWaterData.enqueuePending(amountMl: -10, defaults: defaults) == nil)
        #expect(WidgetWaterData.pending(defaults: defaults).isEmpty)
    }

    @Test func pendingQueueTruncatesOldestBeyondCap() {
        let (defaults, suite) = makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        for index in 0..<(WidgetWaterData.maxPendingCount + 5) {
            _ = WidgetWaterData.enqueuePending(id: "p\(index)", defaults: defaults)
        }
        let pending = WidgetWaterData.pending(defaults: defaults)
        #expect(pending.count == WidgetWaterData.maxPendingCount)
        #expect(pending.first?.id == "p5")
        #expect(pending.last?.id == "p\(WidgetWaterData.maxPendingCount + 4)")
    }

    @Test func queueIdsAreUsableAsCheckInSyncIDs() {
        // 小组件排队 id 直接用作 ActionCheckIn.syncID —— 必须是非空稳定字符串。
        let (defaults, suite) = makeDefaults()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let item = WidgetWaterData.enqueuePending(defaults: defaults)
        #expect(item?.id.isEmpty == false)
        let again = WidgetWaterData.enqueuePending(defaults: defaults)
        #expect(item?.id != again?.id)
    }
}
