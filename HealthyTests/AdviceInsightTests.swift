import Foundation
import Testing

/// O6：建议卡洞察行的取头与文案规则。
/// 只验证「复用引擎结论」这一层：排序取头、正负向回退、无结论返回 nil、免责措辞与目标标题。
struct AdviceInsightTests {
    private func impact(
        _ action: InsightAction,
        delta: Double,
        met: Int = 10,
        notMet: Int = 12
    ) -> ActionImpact {
        ActionImpact(
            action: action,
            daysMet: met,
            daysNotMet: notMet,
            averageStressMet: 40,
            averageStressNotMet: 40 + delta,
            delta: delta,
            impact: ActionImpactEngine.level(for: abs(delta)),
            isPositive: delta > 0
        )
    }

    @Test func positiveSummaryUsesTopPositiveImpact() {
        let summary = ActionImpactSummary(
            daysAnalyzed: 30,
            positive: [impact(.sleep7h, delta: 9.4), impact(.water1500, delta: 3.1)],
            negative: [impact(.shortSleep6h, delta: -4.0)]
        )
        let line = AdviceInsight.line(from: summary)
        #expect(line != nil)
        #expect(line?.isPositive == true)
        #expect(line?.text.contains("睡够 7 小时") == true)
        #expect(line?.text.contains("低 9 分") == true)
        #expect(line?.text.contains("相关不等于因果") == true)
    }

    @Test func negativeOnlySummaryFallsBackToTopNegativeImpact() {
        let summary = ActionImpactSummary(
            daysAnalyzed: 30,
            positive: [],
            negative: [impact(.shortSleep6h, delta: -6.6), impact(.lowSteps3000, delta: -2.2)]
        )
        let line = AdviceInsight.line(from: summary)
        #expect(line != nil)
        #expect(line?.isPositive == false)
        #expect(line?.text.contains("睡眠少于 6 小时") == true)
        #expect(line?.text.contains("高 7 分") == true)
    }

    @Test func emptySummaryReturnsNilSoNoRowIsShown() {
        #expect(AdviceInsight.line(from: .empty) == nil)
        let belowThreshold = ActionImpactSummary(daysAnalyzed: 10, positive: [], negative: [])
        #expect(AdviceInsight.line(from: belowThreshold) == nil)
    }

    @Test func waterActionTitleFollowsConfiguredTarget() {
        let summary = ActionImpactSummary(
            daysAnalyzed: 30,
            positive: [impact(.water1500, delta: 5.0)],
            negative: []
        )
        let line = AdviceInsight.line(from: summary, waterTargetMl: 1800)
        #expect(line?.text.contains("喝水 1800 毫升以上") == true)
    }

    @Test func windowDaysIsShownInCopy() {
        let summary = ActionImpactSummary(
            daysAnalyzed: 60,
            positive: [impact(.sleep7h, delta: 4.0)],
            negative: []
        )
        let line = AdviceInsight.line(from: summary, windowDays: 60)
        #expect(line?.text.hasPrefix("近 60 天") == true)
    }
}
