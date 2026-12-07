import SwiftData
import SwiftUI
import Foundation

/// 数据管理子页面：本地数据统计、示例数据与删除。
struct DataSettingsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \DailyMetrics.dayKey) private var metrics: [DailyMetrics]
    @Query private var scores: [DailyScore]
    @Query private var reports: [DailyReport]
    @Query private var chatSessions: [ChatSession]
    @Query private var checkIns: [ActionCheckIn]
    @State private var message: String?

    var body: some View {
        Form {
            Section("本地数据") {
                LabeledContent("健康数据", value: "\(metrics.count) 天")
                LabeledContent("评分记录", value: "\(scores.count) 天")
                LabeledContent("智能评分", value: "\(reports.count) 天")
                LabeledContent("AI 对话", value: "\(chatSessions.count) 天")
                LabeledContent("本地打卡", value: "\(checkIns.count) 条")
            }
            Section {
                Button("载入示例数据（118 天）") {
                    Task { await installSamples() }
                }
            } footer: {
                Text("写入 118 天演示数据并重算评分，用于首次体验或演示；同日期已有指标会被覆盖。")
            }
            Section {
                Button("删除全部数据", role: .destructive) {
                    deleteAll()
                }
            }
            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("数据管理")
    }

    @MainActor
    private func installSamples() async {
        do {
            #if DEBUG
            let inserted = try DemoDataInstaller.install(into: context)
            #else
            // 正式版没有 DemoDataInstaller（整段被 #if DEBUG 排除），用同口径的演示数据生成器。
            let inserted = try ReleaseSampleDataInstaller.install(into: context)
            #endif
            try await ScoreStore.recomputeAll(in: context)
            message = "已载入示例数据，新增 \(inserted) 天。"
        } catch {
            message = "载入失败：\(error.localizedDescription)"
        }
    }

    private func deleteAll() {
        do {
            try context.delete(model: DailyMetrics.self)
            try context.delete(model: DailyScore.self)
            try context.delete(model: DailyReport.self)
            try context.delete(model: ChatSession.self)
            try context.delete(model: ActionCheckIn.self)
            try context.delete(model: MoodEntry.self)
            try context.save()
            message = "已删除全部本地数据。"
        } catch {
            message = "删除失败：\(error.localizedDescription)"
        }
    }
}

/// 正式版可用的示例数据生成器。
/// 与 DEBUG 版的 `DemoDataInstaller`/`MockHealthData` 同口径：写入最近 118 天指标，
/// 同 dayKey 覆盖、缺失则新增，返回新增天数。之所以独立实现，是因为那两个类型整段被
/// `#if DEBUG` 包裹，正式版无法引用；这里只在用户主动点击时调用，不随启动自动写入。
@MainActor
private enum ReleaseSampleDataInstaller {
    /// 确定性伪随机源，保证每次生成的演示数据一致（独立于 DEBUG 版的 SeededGenerator）。
    private struct Rng: RandomNumberGenerator {
        private var state: UInt64
        init(_ seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    static func install(into context: ModelContext, calendar: Calendar = .current) throws -> Int {
        let days = 118
        let existing = try context.fetch(FetchDescriptor<DailyMetrics>())
        let byKey = Dictionary(existing.map { ($0.dayKey, $0) }, uniquingKeysWith: { first, _ in first })
        let end = DayKey.startOfDay(.now, calendar: calendar)
        var rng = Rng(0x5EED_2026)
        var inserted = 0

        func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }

        for offset in stride(from: days - 1, through: 0, by: -1) {
            let date = DayKey.addingDays(-offset, to: end, calendar: calendar)
            let dayKey = DayKey.key(for: date, calendar: calendar)
            let isToday = offset == 0

            let row: DailyMetrics
            if let cached = byKey[dayKey] {
                row = cached
            } else {
                row = DailyMetrics(dayKey: dayKey, date: date)
                context.insert(row)
                inserted += 1
            }

            let hrv = rounded(46 + 4 * sin(Double(calendar.component(.weekday, from: date)))
                              + Double.random(in: -4...4, using: &rng))
            let restingHR = rounded(58 - ((hrv - 46) * 0.18) + Double.random(in: -1.5...1.5, using: &rng)
                                    + (isToday ? 4 : 0))
            let sleepTotal = rounded(isToday ? 6.3 : 7.3 + Double.random(in: -1...0.9, using: &rng))
            let deep = rounded(max(0.4, sleepTotal * 0.16))
            let rem = rounded(max(0.5, sleepTotal * 0.21))
            let core = rounded(max(0, sleepTotal - deep - rem))
            let awake = rounded(0.15 + Double.random(in: 0...0.25, using: &rng))
            let inBed = rounded(sleepTotal + awake + 0.1)

            var flags = MetricSource.sleep.rawValue | MetricSource.activity.rawValue | MetricSource.vitals.rawValue
            flags |= MetricSource.circadian.rawValue | MetricSource.fitnessBody.rawValue
            flags |= MetricSource.nutrition.rawValue | MetricSource.hrv.rawValue | MetricSource.restingHR.rawValue

            row.hrvSDNN = isToday ? 33.5 : hrv
            row.hrvLatest = hrv
            row.restingHR = restingHR
            row.avgHR = rounded(66 + Double.random(in: -5...5, using: &rng))
            row.walkingHR = rounded(98 + Double.random(in: -8...8, using: &rng))
            row.respiratoryRate = rounded(14.6 + Double.random(in: -0.7...0.7, using: &rng))
            row.spo2 = rounded(97.5 + Double.random(in: -0.9...0.9, using: &rng))
            row.wristTempC = rounded(36.15 + Double.random(in: -0.18...0.18, using: &rng))
            row.sleepTotalH = sleepTotal
            row.deepH = deep
            row.remH = rem
            row.coreH = core
            row.awakeH = awake
            row.inBedH = inBed
            row.sleepEfficiency = rounded(sleepTotal / inBed)
            row.steps = rounded(isToday ? 5200 : 7500 + Double.random(in: -2800...2800, using: &rng))
            row.activeEnergy = rounded(480 + Double.random(in: -130...130, using: &rng))
            row.basalEnergyKcal = rounded(1620 + Double.random(in: -40...40, using: &rng))
            row.exerciseMinutes = rounded(max(0, 28 + Double.random(in: -18...18, using: &rng)))
            row.standMinutes = rounded(max(180, (9 + Double.random(in: -2.5...2.5, using: &rng)) * 60))
            row.vo2Max = isToday ? 40.2 : rounded(42 + Double.random(in: -2...2, using: &rng))
            row.flightsClimbed = rounded(8 + Double.random(in: -4...4, using: &rng))
            row.distanceWalkingKm = rounded(5.5 + Double.random(in: -1.5...1.5, using: &rng))
            row.daylightMinutes = isToday ? 15 : rounded(45 + Double.random(in: -20...20, using: &rng))
            row.mindfulMinutes = isToday ? 0 : rounded(max(0, Double.random(in: 0...15, using: &rng)))
            row.bodyMassKg = isToday ? 70.4 : rounded(70 + Double.random(in: -0.3...0.3, using: &rng))
            row.bodyFatPct = rounded(18 + Double.random(in: -0.4...0.4, using: &rng))
            row.leanBodyMassKg = rounded(57 + Double.random(in: -0.3...0.3, using: &rng))
            row.bmi = rounded(22.5 + Double.random(in: -0.2...0.2, using: &rng))
            row.externalWaterMl = isToday ? 900 : rounded(1000 + Double.random(in: -400...600, using: &rng))
            row.waterTotalMl = row.externalWaterMl
            row.dietaryEnergyKcal = rounded(2100 + Double.random(in: -300...300, using: &rng))
            row.dietaryCarbsG = rounded(250 + Double.random(in: -50...50, using: &rng))
            row.dietaryProteinG = isToday ? 52 : rounded(72 + Double.random(in: -18...18, using: &rng))
            row.dietaryFatG = rounded(72 + Double.random(in: -18...18, using: &rng))
            row.dietaryFiberG = isToday ? 16 : rounded(26 + Double.random(in: -8...8, using: &rng))
            row.dietarySugarG = isToday ? 68 : rounded(45 + Double.random(in: -15...20, using: &rng))
            row.dietarySodiumMg = isToday ? 2700 : rounded(2100 + Double.random(in: -500...400, using: &rng))
            row.dietaryCaffeineMg = rounded(120 + Double.random(in: -70...90, using: &rng))
            row.sourceFlags = flags
            row.updatedAt = .now
        }
        try context.save()
        return inserted
    }
}

#Preview {
    NavigationStack {
        DataSettingsView()
    }
    .modelContainer(for: [DailyMetrics.self, DailyScore.self, DailyReport.self, ChatSession.self, ActionCheckIn.self, MoodEntry.self, CustomFood.self, FrequentFood.self, FoodGroup.self], inMemory: true)
}
