import Foundation

/// O6：把行动洞察引擎（`ActionImpactEngine`）已算出的结论转成首页建议卡的一条洞察行。
///
/// 数据源约定（保守口径）：
/// - 只复用 `ActionImpactEngine.evaluate` 已经产出、且已通过全部门槛
///   （≥14 天样本、两组各 ≥5 天、压力差 ≥2 分）的 `ActionImpactSummary`；
/// - 取正向 / 负向影响里的第一条 —— `evaluate` 已按 delta 排序，第一条即差异最大的结论；
/// - 没有过门槛的结论时返回 nil，调用方不渲染该行 —— 不硬造建议；
/// - 本文件不做任何新的统计计算，只做排序结果的取头与文案拼装。
/// 文案沿用 `ActionDetailView` 的「符合「…」的日子，压力平均低/高 N 分」措辞，
/// 并保留「相关不等于因果」的免责说明。
enum AdviceInsight {
    struct Line: Sendable, Equatable {
        let text: String
        let isPositive: Bool
    }

    /// 从洞察汇总里取一条首页建议文案；无有效结论时返回 nil。
    /// - Parameters:
    ///   - waterTargetMl: 生效的喝水目标（毫升），与洞察页同口径，影响 `water1500` 的标题。
    ///   - caffeineLimitMg: 生效的咖啡因上限（毫克），影响 `caffeineModerate` 的标题。
    ///   - windowDays: 文案里标注的统计窗口天数（与调用方的取数窗口一致）。
    static func line(
        from summary: ActionImpactSummary,
        waterTargetMl: Double = IntakeGoal.defaultWaterTargetMl,
        caffeineLimitMg: Double = IntakeGoal.defaultCaffeineLimitMg,
        windowDays: Int = 30
    ) -> Line? {
        if let top = summary.positive.first {
            return line(for: top, direction: "低", isPositive: true,
                        waterTargetMl: waterTargetMl, caffeineLimitMg: caffeineLimitMg, windowDays: windowDays)
        }
        if let top = summary.negative.first {
            return line(for: top, direction: "高", isPositive: false,
                        waterTargetMl: waterTargetMl, caffeineLimitMg: caffeineLimitMg, windowDays: windowDays)
        }
        return nil
    }

    private static func line(
        for impact: ActionImpact,
        direction: String,
        isPositive: Bool,
        waterTargetMl: Double,
        caffeineLimitMg: Double,
        windowDays: Int
    ) -> Line {
        let title = impact.action.title(
            waterTargetMl: waterTargetMl,
            caffeineLimitMg: caffeineLimitMg
        )
        let text = String(
            format: "近 %d 天，符合「%@」的日子压力平均%@ %.0f 分（相关不等于因果，仅供参考）。",
            windowDays, title, direction, abs(impact.delta)
        )
        return Line(text: text, isPositive: isPositive)
    }
}
