import Foundation
import Testing

/// O7：手表打卡回传 payload 的解析与幂等去重。
struct WatchCheckInRelayTests {
    private var baseDate: Date {
        Date(timeIntervalSince1970: 1_760_000_000)
    }

    private func payload(
        kind: String = WatchCheckInRelay.waterKind,
        amount: Double = 300,
        date: Date? = nil,
        syncID: String = "watch-1"
    ) -> WatchCheckInRelay.Payload {
        WatchCheckInRelay.Payload(
            kind: kind,
            amountMl: amount,
            date: date ?? baseDate,
            syncID: syncID
        )
    }

    private func dictionary(
        kind: Any = WatchCheckInRelay.waterKind,
        amount: Any = 300.0,
        date: Any = 1_760_000_000.0,
        syncID: Any = "watch-1"
    ) -> [String: Any] {
        [
            WatchCheckInRelay.kindKey: kind,
            WatchCheckInRelay.amountKey: amount,
            WatchCheckInRelay.dateKey: date,
            WatchCheckInRelay.syncIDKey: syncID,
        ]
    }

    // MARK: - 解析

    @Test func parseAcceptsValidWaterPayload() {
        let parsed = WatchCheckInRelay.parse(dictionary())
        #expect(parsed != nil)
        #expect(parsed?.kind == WatchCheckInRelay.waterKind)
        #expect(parsed?.amountMl == 300)
        #expect(parsed?.syncID == "watch-1")
    }

    @Test func parseAcceptsNSNumberBridgedValues() {
        // WCSession 投递的数值常以 NSNumber 桥接，直接 as? Double 会失败。
        let parsed = WatchCheckInRelay.parse(dictionary(amount: NSNumber(value: 95.0)))
        #expect(parsed?.amountMl == 95)
    }

    @Test func parseRejectsInvalidEntries() {
        #expect(WatchCheckInRelay.parse(dictionary(kind: "meal")) == nil)
        #expect(WatchCheckInRelay.parse(dictionary(amount: 0)) == nil)
        #expect(WatchCheckInRelay.parse(dictionary(amount: -250)) == nil)
        #expect(WatchCheckInRelay.parse(dictionary(date: 0)) == nil)
        #expect(WatchCheckInRelay.parse(dictionary(syncID: "")) == nil)
        #expect(WatchCheckInRelay.parse([:]) == nil)
    }

    // MARK: - 幂等去重

    @Test func sameSyncIDIsDuplicateEvenIfAmountOrTimeDrifts() {
        let received = [payload(amount: 300, date: baseDate, syncID: "watch-1")]
        let redelivered = payload(amount: 250, date: baseDate.addingTimeInterval(30), syncID: "watch-1")
        #expect(WatchCheckInRelay.isDuplicate(redelivered, in: received))
    }

    @Test func sameKindWithinTolerancesIsDuplicate() {
        let received = [payload(amount: 300, date: baseDate, syncID: "watch-1")]
        // 水量容差 5ml、时间容差 1s：同一杯水的重投（syncID 不同，如 sendMessage 失败转排队后双投）视为同一条。
        #expect(WatchCheckInRelay.isDuplicate(
            payload(amount: 303, date: baseDate.addingTimeInterval(0.8), syncID: "watch-1-retry"),
            in: received
        ))
    }

    @Test func sameKindBeyondToleranceIsNotDuplicate() {
        let received = [payload(amount: 300, date: baseDate, syncID: "watch-1")]
        // 数量差超出 5ml：可能是另一次真实打卡，不能吞。
        #expect(!WatchCheckInRelay.isDuplicate(
            payload(amount: 350, date: baseDate.addingTimeInterval(0.5), syncID: "watch-2"),
            in: received
        ))
        // 时间差超过 1s：即使是相同容量也是另一次打卡。
        #expect(!WatchCheckInRelay.isDuplicate(
            payload(amount: 300, date: baseDate.addingTimeInterval(600), syncID: "watch-2"),
            in: received
        ))
    }

    @Test func differentKindIsNeverDuplicate() {
        let received = [payload(kind: WatchCheckInRelay.waterKind, amount: 95, date: baseDate, syncID: "watch-1")]
        #expect(!WatchCheckInRelay.isDuplicate(
            payload(kind: WatchCheckInRelay.caffeineKind, amount: 95, date: baseDate, syncID: "watch-2"),
            in: received
        ))
    }

    @Test func caffeineToleranceIsOneMilligram() {
        let received = [payload(kind: WatchCheckInRelay.caffeineKind, amount: 95, syncID: "coffee-1")]
        #expect(WatchCheckInRelay.isDuplicate(
            payload(kind: WatchCheckInRelay.caffeineKind, amount: 95.8, syncID: "coffee-1-retry"),
            in: received
        ))
        #expect(!WatchCheckInRelay.isDuplicate(
            payload(kind: WatchCheckInRelay.caffeineKind, amount: 97, syncID: "coffee-2"),
            in: received
        ))
    }

    @Test func emptyHistoryIsNeverDuplicate() {
        #expect(!WatchCheckInRelay.isDuplicate(payload(), in: []))
    }

    // MARK: - 持久化队列

    @Test func storeRoundTripsAndTruncatesOldest() {
        // Swift Testing 并行执行用例，suite 名必须唯一，避免用例之间互相污染。
        let suite = "WatchCheckInRelayTests.store-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        WatchCheckInRelay.Store.record(payload(syncID: "a"), defaults: defaults)
        WatchCheckInRelay.Store.record(payload(syncID: "b"), defaults: defaults)
        #expect(WatchCheckInRelay.Store.load(defaults: defaults).map(\.syncID) == ["a", "b"])

        // 共写入 2 + (maxCount - 1) = maxCount + 1 条，触发截断，恰好丢掉最早的 a。
        for index in 0..<(WatchCheckInRelay.Store.maxCount - 1) {
            WatchCheckInRelay.Store.record(payload(syncID: "x\(index)"), defaults: defaults)
        }
        let stored = WatchCheckInRelay.Store.load(defaults: defaults)
        #expect(stored.count == WatchCheckInRelay.Store.maxCount)
        // 队列满了丢最早：a 被截断，b 仍在最前。
        #expect(stored.first?.syncID == "b")
        #expect(stored.last?.syncID == "x\(WatchCheckInRelay.Store.maxCount - 2)")
    }
}
