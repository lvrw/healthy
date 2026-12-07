import Charts
import SwiftUI

/// 身体年龄详情页。对应 docs/ 原型：环形年龄 + 衰老速度标尺 + 影响因素逐项拆解。
/// B3：删彩虹环，改为「64pt 数字主角 + 差值刻度条」——与衰老速度标尺共用同一套刻度语言。
struct BodyAgeDetailView: View {
    let result: BodyAgeResult
    var notice: String? = nil
    /// 近 60 天身体年龄走势（逐日回算 + 7 天平滑，升序）；样本不足两天时走势卡隐藏。
    var trend: [BodyAgeSample] = []

    @State private var expandedFactor: BodyAgeFactor? = nil
    @State private var showSpeedExplanation = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ageHero
                ageGapScaleCard
                speedCard
                trendCard
                factorsCard
                disclaimerCard
            }
            .padding(16)
        }
        .background(AppScreenBackground(tone: .peach))
        .navigationTitle("身体年龄")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 身体年龄主卡（B3，数字主角）

    private var ageHero: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 数值单元（属性词 + 主数字 + 差值徽章）同属一个视觉单元，
            // 封顶 xxxLarge 由父卡施加到这一组（TYPE_SCALE §7.2.1 / §7.3）。
            VStack(alignment: .leading, spacing: 8) {
                Text("身体年龄")
                    .font(AppType.body)
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    BodyAgeHeroValue(ageText: result.ageText)
                    Text(result.gapText)
                        .font(AppType.cardTitle)
                        .foregroundStyle(result.gapColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(result.gapColor.opacity(0.12), in: Capsule())
                    Spacer(minLength: 0)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            // 以下是句子（TYPE_SCALE §7.3），出笼，不封顶。
            if let age = result.chronologicalAge {
                Text(String(format: "实际年龄 %.1f 岁 · 各项影响合计 %+.1f 岁", age, result.ageGap ?? 0))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let notice {
                Text(notice)
                    .font(.caption2)
                    .foregroundStyle(AppPalette.orangeText)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
    }

    /// B3 差值刻度条：−5 … 0 … +5 岁，与衰老速度标尺同一枚 marker、同一套胶囊轨道，
    /// 视觉上与 speedCard 的刻度条成对。gap 无法估算时 marker 落在中点 0（与徽章「无法估算」并存）。
    private var ageGapScaleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 与 speedCard 的「衰老速度」标题成对，保持页面统一的刻度语言。
            Text("与实际年龄差")
                .font(.headline)
            BodyAgeSpeedScale(
                speed: result.ageGap ?? 0,
                domain: -5...5,
                labels: ("-5岁", "0", "+5岁")
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
    }

    // MARK: - 衰老速度

    private var speedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("衰老速度")
                    .font(.headline)
                Spacer()
                Text(result.level?.label ?? "—")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(result.speedColor)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(result.speedColor.opacity(0.12), in: Capsule())
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(result.speedText)
                    .font(AppType.rounded(.largeTitle))
                    .monospacedDigit()
                    .foregroundStyle(result.speedColor)
                Text("x")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
                if result.isAgingSpeedBaseline {
                    Text("基准 · 数据积累中")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AppPalette.orangeText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppPalette.orange.opacity(0.12), in: Capsule())
                }
                Spacer()
            }

            BodyAgeSpeedScale(speed: result.agingSpeed ?? BodyAgeScale.neutral)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "quote.bubble.fill")
                    .font(.caption)
                    .foregroundStyle(AppPalette.teal)
                Text(result.interpretation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(speedDataNote)
                .font(.caption2)
                .foregroundStyle(.tertiary)

            Divider()

            DisclosureGroup("为什么基准是 1.0x？", isExpanded: $showSpeedExplanation) {
                Text(result.explanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            .font(.subheadline.weight(.medium))
            .tint(AppPalette.purple)
        }
        .appCard()
    }

    private var speedDataNote: String {
        if result.isAgingSpeedBaseline {
            return "每日随健康数据更新 · 约需 \(BodyAgeScale.minimumDataDays) 天连续数据（完整 7 天窗口 + ≥ \(BodyAgeScale.minimumSpanDays) 天趋势）"
        }
        return "每日随健康数据更新 · 近 \(result.sampleSpanDays) 天身体年龄趋势拟合"
    }

    // MARK: - 近期走势（O3）

    /// 近期身体年龄走势小卡：引擎对近 60 天逐日回算（复用衰老速度同一批样本与 7 天平滑口径），
    /// 展示成迷你折线 + 一句走势总结。引擎某天凑不满 7 天输入窗口会跳过该日，折线按日期绘制。
    @ViewBuilder
    private var trendCard: some View {
        if trend.count >= 2 {
            VStack(alignment: .leading, spacing: 12) {
                AppSectionHeader(title: "近期走势", icon: "chart.line.uptrend.xyaxis", tint: AppPalette.purple)
                Chart(trend) { sample in
                    LineMark(
                        x: .value("日期", sample.date),
                        y: .value("身体年龄", sample.bodyAge)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(AppPalette.purple)
                    .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 56)
                .accessibilityHidden(true)
                Text(trendSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .appCard()
        }
    }

    /// 走势总结句：起点 → 终点 + 方向判断（±0.3 岁以内算持平，避免把噪声读成趋势）。
    private var trendSummary: String {
        guard let first = trend.first, let last = trend.last else { return "" }
        let delta = last.bodyAge - first.bodyAge
        let direction: String
        if delta <= -0.3 {
            direction = "整体在变年轻"
        } else if delta >= 0.3 {
            direction = "整体在变老"
        } else {
            direction = "基本持平"
        }
        let span = Calendar.current.dateComponents([.day], from: first.date, to: last.date).day ?? 0
        return String(format: "近 %d 天从 %.1f 岁到 %.1f 岁，%@。", span, first.bodyAge, last.bodyAge, direction)
    }

    // MARK: - 影响因素

    private var factorsCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("影响因素")
                .font(.headline)
            Text("各维度相对参考带的加减岁数，展开可查看当前值与算式")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, 6)

            let factors = BodyAgeFactor.allCases.sorted { $0.order < $1.order }
            ForEach(Array(factors.enumerated()), id: \.element.id) { item in
                factorRow(
                    factor: item.element,
                    adjustment: result.adjustments.first { $0.factor == item.element }
                )
                if item.offset < factors.count - 1 {
                    Divider().opacity(0.6)
                }
            }

            Text("饮水量为健康 App 同步值与本 App 喝水打卡的合并结果，饮食质量来自健康 App 的营养记录，两者均取近 7 日均值；睡眠效率、HRV、BMI、血压、血糖、日照与正念为扩展维度，取近 7 日均值或最近一次读数。今日尚未过完时，累计型指标按清醒 / 日光窗口进度折算，睡眠时段不计入；缺失的维度不参与估算。原型中的 Z1–Z3 / Z4–Z5 训练时长与力量训练时长暂无对应数据源（TODO: 接入 workouts 心率区间）；体脂率需要档案里填写性别。")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, 10)
        }
        .appCard()
    }

    private func factorRow(factor: BodyAgeFactor, adjustment: BodyAgeAdjustment?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    expandedFactor = expandedFactor == factor ? nil : factor
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: factor.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(factorColor(adjustment))
                        .frame(width: 28, height: 28)
                        .background(factorColor(adjustment).opacity(0.12), in: Circle())
                    Text(factor.title)
                        .font(.subheadline)
                        .foregroundStyle(adjustment == nil ? .secondary : .primary)
                    Spacer()
                    if let adjustment {
                        Text(String(format: "%+.1f 岁", adjustment.years))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(factorColor(adjustment))
                    } else {
                        Text("暂无数据")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(expandedFactor == factor ? 90 : 0))
                }
                .contentShape(Rectangle())
                .padding(.vertical, 11)
            }
            .buttonStyle(.plain)

            if expandedFactor == factor {
                VStack(alignment: .leading, spacing: 7) {
                    if let adjustment {
                        detailLine("当前值", adjustment.measured)
                        detailLine("参考带", adjustment.reference)
                        detailLine("怎么算", adjustment.formula)
                        Text(adjustment.note)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("近 7 天没有读到这一项的数据，或缺少计算所需的前提（例如性别）。缺失的维度不参与加减，也不会被当成 0 分凑数。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Color(.tertiarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func detailLine(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .leading)
            Text(value)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func factorColor(_ adjustment: BodyAgeAdjustment?) -> Color {
        guard let years = adjustment?.years else { return .secondary }
        if years > 0.05 { return AppPalette.orangeText }
        if years < -0.05 { return AppPalette.greenText }
        return .secondary
    }

    // MARK: - 说明

    private var disclaimerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            AppSectionHeader(title: "关于这个估算", icon: "info.circle.fill", tint: AppPalette.purple)
            Text("身体年龄 = 实际年龄 + 各项影响之和。每一项都相对自己的参考带加减，并单独封顶；缺失的数据不参与计算。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("衰老速度看的是最近这段时间身体年龄的变化快慢，1.0x 表示与日历同速。两者都是娱乐性可视化估算，所有系数为经验设定，不是医学指标，也不能替代医生诊断。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("数据来源：本机 HealthKit 近 7 日窗口；每日随同步更新。")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .appCard()
    }
}

/// B3：64pt 主数字单元。64 是非档位字号（介于 largeTitle 34 与显示级之间），
/// 不进 token、就地 `@ScaledMetric(relativeTo: .largeTitle)` 保真缩放（TYPE_SCALE §一 B / §四）。
/// 封顶 xxxLarge 必须由父卡施加到本子视图才生效（§7.2.1，样板同原 BodyAgeRingValue）；
/// 差值徽章在父卡与数值同一封顶子树内，句子 caption 出笼。
private struct BodyAgeHeroValue: View {
    let ageText: String

    @ScaledMetric(relativeTo: .largeTitle) private var ageValueSize: CGFloat = 64

    var body: some View {
        Text(ageText)
            .font(.system(size: ageValueSize, weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .contentTransition(.numericText())
    }
}

/// 原型里的 -1x ~ 3x 渐变标尺，1x 为中性基准刻度。
/// B3 泛化：`domain` / `labels` 带默认值，速度卡既有调用点行为零变化；
/// 差值刻度条传 `domain: -5...5` 与对应端点标签复用同一套几何与 marker。
struct BodyAgeSpeedScale: View {
    var speed: Double
    var showLabels: Bool = true
    /// 刻度域，默认为衰老速度的 −1x…3x（`BodyAgeScale.lower…upper`）。
    var domain: ClosedRange<Double> = BodyAgeScale.lower...BodyAgeScale.upper
    /// 左 / 中 / 右三个端点标注，默认为速度标尺的刻度文案。
    var labels: (String, String, String) = ("-1x", "1x", "3x")

    private var fraction: CGFloat {
        let clamped = min(max(speed, domain.lowerBound), domain.upperBound)
        return CGFloat((clamped - domain.lowerBound) / (domain.upperBound - domain.lowerBound))
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let width = geo.size.width
                let markerX = min(max(width * fraction, 7), width - 7)
                ZStack(alignment: .topLeading) {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [AppPalette.green, AppPalette.teal, AppPalette.sky, AppPalette.purple, AppPalette.orange],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: width, height: 8)
                        .position(x: width / 2, y: 8)
                    // 基准点在标尺正中（速度 1x / 差值 0 岁），作为参考线。
                    Capsule()
                        .fill(Color.primary.opacity(0.55))
                        .frame(width: 2, height: 14)
                        .position(x: width / 2, y: 8)
                    Circle()
                        .fill(Color.primary)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
                        .position(x: markerX, y: 8)
                }
            }
            .frame(height: 18)

            if showLabels {
                HStack {
                    Text(labels.0)
                    Spacer()
                    Text(labels.1)
                    Spacer()
                    Text(labels.2)
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
            }
        }
    }
}

/// 摘要卡与详情页共用的展示口径，避免两处数字/配色漂移。
extension BodyAgeResult {
    var ageText: String {
        guard let bodyAge else { return "—" }
        return String(format: "%.1f", bodyAge)
    }

    var gapText: String {
        guard let gap = ageGap else { return "无法估算" }
        if abs(gap) < 0.05 { return "与实际年龄持平" }
        return String(format: "%@ %.1f 岁", gap > 0 ? "多" : "少", abs(gap))
    }

    /// 不带符号的一位小数，页面自行拼接「x」；负值自带「-」。
    var speedText: String {
        guard let speed = agingSpeed else { return "—" }
        return String(format: "%.1f", speed)
    }

    var gapColor: Color {
        guard let gap = ageGap else { return .secondary }
        if abs(gap) < 0.05 { return .secondary }
        return gap > 0 ? AppPalette.orangeText : AppPalette.greenText
    }

    var speedColor: Color {
        guard let level else { return .secondary }
        switch level {
        case .younger: return AppPalette.greenText
        case .normal: return AppPalette.skyText
        case .accelerated: return AppPalette.orangeText
        }
    }
}

// configured by qoder
