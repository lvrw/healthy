import Foundation

enum SleepHRLevel: String, Sendable, Equatable {
    case excellent
    case normal
    case high

    var label: String {
        switch self {
        case .excellent: return "优秀"
        case .normal: return "正常"
        case .high: return "偏高"
        }
    }
}

enum DipLevel: String, Sendable, Equatable {
    case low
    case normal
    case good

    var label: String {
        switch self {
        case .low: return "偏低"
        case .normal: return "正常"
        case .good: return "优秀"
        }
    }
}

enum SleepAnalysisEngine {
    // 恢复性睡眠 = 深睡 + REM；参考带合计 33%–48%（深睡 13–23%、REM 20–25%）。
    static let restorativeLow = 0.33
    static let restorativeHigh = 0.48

    static func restorativeRatio(deepH: Double?, remH: Double?, totalH: Double?) -> Double? {
        guard let totalH, totalH > 0 else { return nil }
        return ((deepH ?? 0) + (remH ?? 0)) / totalH
    }

    /// 仅展示分：带下线性 0→80，带内 80→100，带上封顶；不参与 Readiness/Stress 加权。
    static func restorativeScore(ratio: Double) -> Double {
        let clamped = max(0, ratio)
        let score: Double
        if clamped < restorativeLow {
            score = 80 * clamped / restorativeLow
        } else if clamped <= restorativeHigh {
            score = 80 + 20 * (clamped - restorativeLow) / (restorativeHigh - restorativeLow)
        } else {
            score = 100
        }
        return score.rounded()
    }

    static func heartRateLevel(_ hr: Double) -> SleepHRLevel {
        if hr > 75 { return .high }
        if hr >= 60 { return .normal }
        return .excellent
    }

    /// 夜间心率下降（原「心率 dip」）= (基线心率 − 睡眠平均心率) / 基线心率。
    /// 基线取过去 3 天平均静息心率，不用当天的日间心率反推值：当天数据仍在变化，
    /// 用它反推会让 dip 随当天活动大幅波动，静息基线更稳定。
    static func dipPercent(baselineHR: Double?, sleepHR: Double?) -> Double? {
        guard let baselineHR, baselineHR > 0, let sleepHR else { return nil }
        return (baselineHR - sleepHR) / baselineHR * 100
    }

    /// 近 3 天平均静息心率（dip 基线）：`recent` 为按日期倒序、不含当天的静息心率序列；
    /// 只取最近 3 个自然日的有效读数（经 MetricSanitizer 过滤）求均值，避免拿一周前的
    /// 旧数据冒充「近 3 天」；3 天内无有效读数返回 nil。
    static func baselineRestingHR(_ recent: [Double?]) -> Double? {
        let values = recent.prefix(3).compactMap { MetricSanitizer.value($0, in: MetricRange.restingHR) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// dip 仅在「睡眠已结束」时有意义：当天仍在进行、且睡眠窗口尚未结束（now < 睡眠结束时间）
    /// 时，睡眠平均心率只覆盖睡眠前半段，会低估睡眠心率、高估 dip，因此醒来前一律判为
    /// 无数据（返回 nil）。历史日期的睡眠早已结束，正常计算；当天但已醒来的，也正常计算。
    /// 用 dayKey 与当天 key 比较，避免 date 时区/取整歧义。
    static func dipPercentForDay(
        baselineHR: Double?,
        sleepHR: Double?,
        dayKey: String,
        sleepEnd: Date? = nil,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Double? {
        guard let dip = dipPercent(baselineHR: baselineHR, sleepHR: sleepHR) else { return nil }
        if dayKey == DayKey.key(for: now, calendar: calendar),
           let sleepEnd, now < sleepEnd {
            return nil
        }
        return dip
    }

    static func dipLevel(_ dip: Double) -> DipLevel {
        if dip < 10 { return .low }
        if dip <= 20 { return .normal }
        return .good
    }

    /// 样本按日期落入 [start, end) 睡眠窗口归档；每类型一次全量查询后在代码内聚合。
    static func aggregate(
        heartRate: [TimedValue],
        hrv: [TimedValue],
        respiratory: [TimedValue],
        spo2: [TimedValue],
        windows: [String: DateInterval]
    ) -> [String: SleepWindowStats] {
        var result: [String: SleepWindowStats] = [:]
        for (key, window) in windows {
            func values(_ samples: [TimedValue]) -> [Double] {
                samples.compactMap { sample in
                    sample.date >= window.start && sample.date < window.end ? sample.value : nil
                }
            }
            let hrValues = values(heartRate)
            var stats = SleepWindowStats()
            stats.avgHR = ScoreSupport.mean(hrValues)
            stats.minHR = hrValues.min()
            stats.maxHR = hrValues.max()
            stats.avgHRV = ScoreSupport.mean(values(hrv))
            stats.avgResp = ScoreSupport.mean(values(respiratory))
            stats.avgSpo2 = ScoreSupport.mean(values(spo2))
            result[key] = stats
        }
        return result
    }
}

// configured by qoder