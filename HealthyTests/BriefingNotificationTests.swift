import Foundation
import Testing
import UserNotifications

/// O1 晨报 / 晚间回顾本地通知的文案纯函数回归测试。
///
/// 通知文案是「给定数据 → 文案」的纯函数（BriefingNotification.content），
/// 不触碰 UserNotifications / SwiftData，可直接单测。三种必测口径：
/// 1. 正常日：有数据且数据日期 == 今天 → 标注「截至今晨同步」（早报）；
/// 2. 数据为空：从没同步过 → 不出现任何数字，只提示打开 App；
/// 3. 跨天口径：数据是昨天 → 「昨日回顾」；更早 → 「回顾 M月d日 的数据」。
struct BriefingNotificationTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func dayKey(_ date: Date) -> String {
        DayKey.key(for: date, calendar: calendar)
    }

    // MARK: - Case 1：正常日（今晨同步口径）

    @Test("正常日：早报展示睡眠/状态/饮水并标注「截至今晨同步」")
    func normalMorningWithTodayData() {
        let today = date(2026, 12, 15)
        let facts = BriefingNotification.Facts(
            dayKey: dayKey(today),
            readiness: 82.4,
            stress: 33.0,
            sleepHours: 7.25,
            waterMl: 1850.0
        )
        let copy = BriefingNotification.content(
            for: .morning, facts: facts, todayKey: dayKey(today), calendar: calendar
        )
        #expect(copy.title == "早安，健康晨报")
        #expect(copy.body.contains("截至今晨同步"))
        // 有身体状态分时不再重复报压力分。
        #expect(copy.body.contains("睡眠 7 小时 15 分"))
        #expect(copy.body.contains("身体状态 82 分"))
        #expect(copy.body.contains("喝水 1850 毫升"))
        #expect(!copy.body.contains("压力"))
    }

    @Test("正常日：晚间通知对当天数据标注「今日至今」")
    func normalEveningWithTodayData() {
        let today = date(2026, 12, 15, 21)
        let facts = BriefingNotification.Facts(
            dayKey: dayKey(today),
            readiness: nil,
            stress: 41.6,
            sleepHours: nil,
            waterMl: nil
        )
        let copy = BriefingNotification.content(
            for: .evening, facts: facts, todayKey: dayKey(today), calendar: calendar
        )
        #expect(copy.title == "今晚的健康回顾")
        #expect(copy.body.contains("今日至今"))
        // 身体状态缺位时诚实退回压力分；没有的项不编数字。
        #expect(copy.body.contains("压力 42 分"))
        #expect(!copy.body.contains("睡眠"))
        #expect(!copy.body.contains("喝水"))
    }

    // MARK: - Case 2：数据为空

    @Test("数据为空：不编造任何数字，只提示同步")
    func emptyDataShowsSyncHint() {
        let today = date(2026, 12, 15)
        let empty = BriefingNotification.Facts()
        for kind in BriefingNotification.Kind.allCases {
            let copy = BriefingNotification.content(
                for: kind, facts: empty, todayKey: dayKey(today), calendar: calendar
            )
            // 不编造数字：正文不得出现任何具体数值（时长 / 分数 / 毫升）。
            #expect(copy.body.rangeOfCharacter(from: .decimalDigits) == nil)
            #expect(!copy.body.contains("小时"))
            #expect(!copy.body.contains("毫升"))
            #expect(copy.body.contains("同步"))
            #expect(!copy.body.contains("截至今晨"))
            #expect(!copy.body.contains("昨日"))
        }
    }

    @Test("部分数据为空：只报有数据的项，不出现 0 分占位")
    func partialDataOmitsMissingItems() {
        let today = date(2026, 12, 15)
        let facts = BriefingNotification.Facts(
            dayKey: dayKey(today),
            readiness: nil,
            stress: nil,
            sleepHours: 6.5,
            waterMl: nil
        )
        let copy = BriefingNotification.content(
            for: .morning, facts: facts, todayKey: dayKey(today), calendar: calendar
        )
        #expect(copy.body.contains("睡眠 6 小时 30 分"))
        // 缺位的项不报 0 占位：没有压力、状态与饮水字样。
        #expect(!copy.body.contains("压力"))
        #expect(!copy.body.contains("身体状态"))
        #expect(!copy.body.contains("喝水"))
    }

    // MARK: - Case 3：跨天口径

    @Test("跨天：昨日数据标注「昨日回顾」")
    func yesterdayDataIsLabeledAsReview() {
        let today = date(2026, 12, 15)
        let yesterdayKey = dayKey(date(2026, 12, 14))
        let facts = BriefingNotification.Facts(
            dayKey: yesterdayKey, readiness: 70, stress: nil, sleepHours: 8, waterMl: 1200
        )
        let copy = BriefingNotification.content(
            for: .morning, facts: facts, todayKey: dayKey(today), calendar: calendar
        )
        #expect(copy.body.contains("昨日回顾"))
        #expect(!copy.body.contains("截至今晨同步"))
        #expect(copy.body.contains("睡眠 8 小时"))
    }

    @Test("跨天：更早的数据标注具体日期，不冒充新鲜数据")
    func staleDataShowsExplicitDate() {
        let today = date(2026, 12, 15)
        let staleKey = dayKey(date(2026, 12, 8))
        let facts = BriefingNotification.Facts(
            dayKey: staleKey, readiness: 65, stress: nil, sleepHours: nil, waterMl: nil
        )
        let copy = BriefingNotification.content(
            for: .evening, facts: facts, todayKey: dayKey(today), calendar: calendar
        )
        #expect(copy.body.contains("回顾"))
        #expect(copy.body.contains("12月8日"))
        #expect(!copy.body.contains("今日至今"))
    }

    // MARK: - 排程请求

    @Test("两条通知使用固定时刻与稳定 identifier，触发器为每日重复")
    func requestUsesFixedTimesAndStableIdentifiers() {
        let facts = BriefingNotification.Facts(dayKey: "2026-12-14", readiness: 70)
        let morning = BriefingNotification.request(
            for: .morning, facts: facts, todayKey: "2026-12-15", calendar: calendar
        )
        let evening = BriefingNotification.request(
            for: .evening, facts: facts, todayKey: "2026-12-15", calendar: calendar
        )
        #expect(morning.identifier == "healthy.briefing.morning")
        #expect(evening.identifier == "healthy.briefing.evening")
        let morningTrigger = morning.trigger as? UNCalendarNotificationTrigger
        let eveningTrigger = evening.trigger as? UNCalendarNotificationTrigger
        #expect(morningTrigger?.dateComponents.hour == 7)
        #expect(morningTrigger?.dateComponents.minute == 30)
        #expect(morningTrigger?.repeats == true)
        #expect(eveningTrigger?.dateComponents.hour == 21)
        #expect(eveningTrigger?.dateComponents.minute == 30)
    }
}
