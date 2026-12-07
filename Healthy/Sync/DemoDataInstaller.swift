#if DEBUG
import Foundation
import SwiftData

@MainActor
enum DemoDataInstaller {
    static func install(into context: ModelContext, calendar: Calendar = .current) throws -> Int {
        let dtos = MockHealthData.dailyMetrics(calendar: calendar)
        let existing = try context.fetch(FetchDescriptor<DailyMetrics>())
        // 不能用 uniqueKeysWithValues：历史数据里若出现重复 dayKey 会直接 trap，
        // 而这条路径由用户手动点「载入示例数据」触发，崩溃现场很难复现。保留先取到的一条。
        let byKey = Dictionary(existing.map { ($0.dayKey, $0) }, uniquingKeysWith: { first, _ in first })
        var inserted = 0

        for dto in dtos {
            if let row = byKey[dto.dayKey] {
                row.apply(dto)
            } else {
                let row = DailyMetrics(dayKey: dto.dayKey, date: dto.date)
                row.apply(dto)
                context.insert(row)
                inserted += 1
            }
        }
        try context.save()
        return inserted
    }
}
#endif
