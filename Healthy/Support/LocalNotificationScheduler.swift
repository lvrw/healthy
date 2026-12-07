import Foundation
import UserNotifications

/// O1 晨报 / 晚间回顾本地通知。
///
/// 结构分两层：
/// - `BriefingNotification`：纯逻辑。通知文案是「给定数据 → 文案」的纯函数，
///   不触碰 SwiftData / UserNotifications，可直接单测（见 HealthyTests/BriefingNotificationTests.swift）。
/// - `LocalNotificationScheduler`：UNUserNotificationCenter 的薄封装。
///   只做「开关 / 授权 / 排程」三件事，不含业务判断。
///
/// 口径纪律（必须诚实）：调度时只能拿到「最近一次同步完成」的数据，正文必须
/// 标注数据属于哪一天（`content(for:todayKey:calendar:)` 的 scopeLabel 规则），
/// 绝不把昨日数据写成「今天」。LLM 晨报仍留在 App 内详情页，通知里只有预计算摘要。
enum BriefingNotification {
    /// 通知种类与触发时刻。时刻可在发布前调整（本地时间，24 小时制）。
    /// 07:30 早报：多数用户尚未同步当日完整数据，通常展示的是今晨 / 昨日口径。
    /// 21:30 晚间回顾：当日数据大部分已齐，但若没同步过仍可能回落到昨日口径。
    static let morningHour = 7
    static let morningMinute = 30
    static let eveningHour = 21
    static let eveningMinute = 30

    enum Kind: String, CaseIterable, Sendable {
        case morning
        case evening

        /// 系统通知标识：早晨 / 晚间各一条，重复排程按同 ID 覆盖。
        var identifier: String { "healthy.briefing.\(rawValue)" }

        var title: String {
            switch self {
            case .morning: return "早安，健康晨报"
            case .evening: return "今晚的健康回顾"
            }
        }

        var components: DateComponents {
            var value = DateComponents()
            value.hour = self == .morning ? BriefingNotification.morningHour : BriefingNotification.eveningHour
            value.minute = self == .morning ? BriefingNotification.morningMinute : BriefingNotification.eveningMinute
            return value
        }
    }

    /// 排程时能拿到的数据快照。全部是值类型：调度器在主线程从 SwiftData 取好后传入。
    /// 任何一项为 nil 都表示「这项没有数据」，文案里绝不为它编数字。
    struct Facts: Sendable, Equatable {
        /// 最近一次同步完成的那一天（yyyy-MM-dd）。
        var dayKey: String?
        /// 当日身体状态分（0–100）。
        var readiness: Double?
        /// 当日压力分（0–100，越低越好）。
        var stress: Double?
        /// 睡眠总时长（小时）。
        var sleepHours: Double?
        /// 当日饮水合并总量（毫升）。
        var waterMl: Double?
    }

    /// 通知正文。返回 (title, body)。
    ///
    /// 口径规则（scopeLabel）：
    /// - `facts.dayKey == todayKey`：早报标「截至今晨同步」、晚间标「今日至今」；
    /// - `facts.dayKey == 昨天`：标「昨日回顾」；
    /// - 更早：标「回顾 M月d日 的数据」（明确指出数据旧到哪天，不冒充新鲜）；
    /// - `facts.dayKey == nil`（从没同步过）：不写任何数字，只提示打开 App 同步。
    static func content(
        for kind: Kind,
        facts: Facts,
        todayKey: String,
        calendar: Calendar = .current
    ) -> (title: String, body: String) {
        guard let dayKey = facts.dayKey else {
            let body = kind == .morning
                ? "还没有同步到健康数据。打开 App 授权并同步一次，明天这里就是你的睡眠与状态摘要。"
                : "还没有同步到健康数据。打开 App 同步一次，就能看到今天的活动与压力回顾。"
            return (kind.title, body)
        }

        let scopeLabel = scopeLabel(
            dayKey: dayKey, todayKey: todayKey, kind: kind, calendar: calendar
        )

        var parts: [String] = []
        if let sleep = facts.sleepHours {
            parts.append("睡眠 \(sleepText(sleep))")
        }
        if let readiness = facts.readiness {
            parts.append("身体状态 \(Int(readiness.rounded())) 分")
        } else if let stress = facts.stress {
            // 没有身体状态分时退回压力分；两者都有时只报身体状态，避免摘要过长。
            parts.append("压力 \(Int(stress.rounded())) 分")
        }
        if let water = facts.waterMl {
            parts.append("喝水 \(Int(water.rounded())) 毫升")
        }

        let summary = parts.isEmpty ? "今天还没有可展示的数据。" : parts.joined(separator: " · ")
        return (kind.title, "\(scopeLabel)：\(summary)")
    }

    /// 数据属于哪一天的诚实标注。
    static func scopeLabel(
        dayKey: String,
        todayKey: String,
        kind: Kind,
        calendar: Calendar
    ) -> String {
        if dayKey == todayKey {
            return kind == .morning ? "截至今晨同步" : "今日至今"
        }
        if let day = DayKey.date(from: dayKey, calendar: calendar),
           let today = DayKey.date(from: todayKey, calendar: calendar) {
            let yesterday = DayKey.key(for: DayKey.addingDays(-1, to: today, calendar: calendar), calendar: calendar)
            if dayKey == yesterday {
                return "昨日回顾"
            }
            let label = day.formatted(.dateTime.month().day())
            return "回顾 \(label) 的数据"
        }
        return "回顾历史数据"
    }

    /// 睡眠时长 → 「7 小时 15 分」，不足 1 小时只报分钟。
    static func sleepText(_ hours: Double) -> String {
        let totalMinutes = Int((hours * 60).rounded())
        let h = totalMinutes / 60
        let m = totalMinutes % 60
        if h == 0 { return "\(m) 分钟" }
        if m == 0 { return "\(h) 小时" }
        return "\(h) 小时 \(m) 分"
    }

    /// 一条通知的排程请求：每日重复触发，内容为当前快照下的文案。
    static func request(
        for kind: Kind,
        facts: Facts,
        todayKey: String,
        calendar: Calendar = .current
    ) -> UNNotificationRequest {
        let copy = content(for: kind, facts: facts, todayKey: todayKey, calendar: calendar)
        let content = UNMutableNotificationContent()
        content.title = copy.title
        content.body = copy.body
        content.sound = .default
        return UNNotificationRequest(
            identifier: kind.identifier,
            content: content,
            // 每天同一时刻重复；进入前台 / 同步完成后按同 identifier 重排即更新内容。
            trigger: UNCalendarNotificationTrigger(dateMatching: kind.components, repeats: true)
        )
    }
}

/// UNUserNotificationCenter 薄封装：开关 / 授权 / 重排。
/// MainActor 隔离：调用点（设置页开关、App 回前台）都在主线程。
@MainActor
final class LocalNotificationScheduler {
    /// 开关存本机偏好，默认关。设置页通过 @AppStorage 读写同一个 key。
    static let enabledDefaultsKey = "healthy.briefingNotifications"

    static let shared = LocalNotificationScheduler()

    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    /// 只在用户打开开关时请求授权。返回是否获得授权。
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// 用最新数据重排两条每日通知。
    /// 「更新内容」与「首次排程」走同一条路径：按 identifier 移除旧条目再添加，
    /// 这是系统推荐的更新已排程通知内容的方式（重复触发器保持每天同一时刻）。
    /// App 每次进入前台 / 同步完成后调用一次。
    func reschedule(facts: BriefingNotification.Facts, calendar: Calendar = .current) async {
        let todayKey = DayKey.key(for: .now, calendar: calendar)
        let identifiers = BriefingNotification.Kind.allCases.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        for kind in BriefingNotification.Kind.allCases {
            let request = BriefingNotification.request(
                for: kind, facts: facts, todayKey: todayKey, calendar: calendar
            )
            try? await center.add(request)
        }
    }

    /// 开关关闭：清空所有 pending 通知。
    func disable() async {
        center.removeAllPendingNotificationRequests()
    }
}
