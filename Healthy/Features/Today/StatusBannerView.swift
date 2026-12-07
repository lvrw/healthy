import SwiftUI

/// 状态区展示样式：详情页沿用 inline（左对齐、紧凑）；今日首页用 card（状态色卡，第一张卡）。
enum StatusBannerStyle {
    case inline
    case card
}

struct StatusBannerView: View {
    let stress: Double?
    let readiness: Double?
    var confidenceRaw: String? = nil
    /// 原型 hero 文案右侧的 ⓘ 按钮，用于打开「压力水平」说明弹层。
    var onInfo: (() -> Void)? = nil
    /// B2：主动作（打开压力详情）。点击区收窄到「状态大字 + 四段条 + 分数行」，
    /// 不再覆盖 ⓘ 与问候语；VoiceOver 下主动作与 ⓘ 是两个独立可聚焦的动作。
    var onTap: (() -> Void)? = nil
    /// 简介整块可点进入详情时，在状态区最下方显示向下箭头。
    var showsChevron: Bool = false
    var style: StatusBannerStyle = .inline
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// P1-9：状态横幅主数值 32pt（原 AppType.display(32)）落在档位空隙，等比保留。
    /// 仅 inline 样式使用（行为零变化）；card 样式的大字在 StatusStateWord 内独立声明并封顶。
    @ScaledMetric(relativeTo: .title) private var stateWordSize: CGFloat = 32

    private var presentation: TodayStatusPresentation {
        TodayStatusPresentation.make(stress: stress)
    }

    /// 原型句式「Hi …，你今日综合压力状态」。原型含具体用户名，当前 App 无该字段，
    /// 因此不硬编码人名，保留句式与信息按钮。
    private var caption: String { "Hi，你今日综合压力状态" }

    /// 原型状态大字为四档名称（状态优秀 / 状态正常 / 注意压力 / 压力过载）。
    private var stateWord: String {
        presentation.level?.displayName ?? presentation.word
    }

    var body: some View {
        Group {
            switch style {
            case .inline: inlineBody
            case .card: cardBody
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: presentation.bandPosition)
    }

    // MARK: - 详情页 / 弹层内的紧凑样式

    private var inlineBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                infoLabel
                Spacer()
                if let confidenceRaw {
                    ConfidenceBadge(raw: confidenceRaw)
                }
            }
            Text(stateWord)
                .font(.system(size: stateWordSize, weight: .bold, design: .rounded))
                .foregroundStyle(presentation.level?.tint ?? Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.opacity)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                scoreLine
                Spacer()
                Text("相对 28 天个人基线 · 非医疗诊断")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            StressStatusScaleView(presentation: presentation)
                .frame(height: 20)
                .accessibilityLabel("压力状态四段指示，当前为\(stateWord)")
        }
        .padding(.top, 8)
    }

    // MARK: - 今日首页状态色卡（H3）

    /// H3：第一张卡。底色随压力等级软着色（`level.tint.opacity(0.10)`，沿用
    /// ConfidenceBadge / factorRow 已验证的 0.10–0.12 软底模式，0.10 更收敛）；
    /// 文字仍用 ink / secondary，不用 tint——颜色只负责「一眼读出状态」。
    /// B2 拆好的 Button 结构保留，只是从 heroBody 变成卡体：主动作收窄到
    /// 「状态大字 + 四段条 + 分数行」，ⓘ 与 chevron 语义不变。
    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                infoLabel
                Spacer()
                if let confidenceRaw {
                    ConfidenceBadge(raw: confidenceRaw)
                }
            }
            Button {
                onTap?()
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    // 状态大字：32pt `@ScaledMetric` 在独立子视图内，
                    // 封顶 xxxLarge 由父卡（本 body）施加才生效（TYPE_SCALE §7.2.1）。
                    StatusStateWord(text: stateWord, tint: presentation.level?.tint)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    StressStatusScaleView(presentation: presentation)
                        .frame(height: 20)
                        .accessibilityLabel("压力状态四段指示，当前为\(stateWord)")
                    HStack(spacing: 8) {
                        scoreLine
                        // A5：整块点进去是压力详情 sheet（从下往上推），箭头必须指向真实动作。
                        // chevron 是指向主动作的装饰性指示符（无独立动作），随主动作可点。
                        if showsChevron {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(onTap == nil)
            .accessibilityHint(onTap != nil ? "轻点查看今日压力详情" : "")
        }
        // level 为 nil（无评分）时退回普通卡片底色，软底只在有语义时出现。
        .appCard(
            background: presentation.level?.tint.opacity(0.10)
                ?? Color(.secondarySystemGroupedBackground)
        )
    }

    private var infoLabel: some View {
        HStack(spacing: 6) {
            Text(caption)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppPalette.ink2)
            if let onInfo {
                Button(action: onInfo) {
                    Image(systemName: "info.circle")
                        .font(AppType.body)
                        .foregroundStyle(AppPalette.ink4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看压力水平说明")
            }
        }
    }

    @ViewBuilder
    private var scoreLine: some View {
        if let stress, let readiness {
            // B4：分数行与 trendCard 的压力曲线重复，把「数字身份」让给状态大字——
            // 降为 caption + tertiary，只保留核对用的小字角色。
            Text("状态 \(Int(readiness.rounded())) · 压力 \(Int(stress.rounded()))")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .contentTransition(.numericText())
        } else {
            Text("基线积累中，继续佩戴手表")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}

/// H3 状态卡的状态大字单元。`@ScaledMetric` 是 View 属性包装器，封顶必须由父级
/// 施加到这个子视图上才生效（TYPE_SCALE §7.2.1）；语义保持与原 hero 的 32pt 基准一致。
private struct StatusStateWord: View {
    let text: String
    /// level 为 nil（无评分）时退回 secondary。
    let tint: Color?

    @ScaledMetric(relativeTo: .title) private var stateWordSize: CGFloat = 32

    var body: some View {
        Text(text)
            .font(.system(size: stateWordSize, weight: .bold, design: .rounded))
            .foregroundStyle(tint ?? Color.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .contentTransition(.opacity)
    }
}

/// 压力状态四段指示条：从左到右为 压力过载 → 注意压力 → 状态正常 → 状态优秀。
struct StressStatusScaleView: View {
    let presentation: TodayStatusPresentation

    var body: some View {
        GeometryReader { geometry in
            band(width: geometry.size.width)
        }
        .frame(height: 20)
    }

    /// 原型状态条从左到右为 压力过载 → 注意压力 → 状态正常 → 状态优秀，
    /// 与内部 stress 数值方向相反，且四段不等宽（1:1:1:2.4）。
    /// 将 stress 映射到所属等级段的区间内，保证 marker 颜色与所在分段一致。
    private func markerFraction(level: StressLevel?) -> Double? {
        guard let level, let position = presentation.bandPosition else { return nil }
        let stress = min(max(position, 0), 1)
        let segments = presentation.bandSegments
        guard segments.count == 4 else { return nil }
        let total = AppStatusScale.weights.reduce(0, +)
        var cumulative: [Double] = [0]
        for weight in AppStatusScale.weights {
            cumulative.append((cumulative.last ?? 0) + weight / total)
        }
        let bounds: (Double, Double, Double, Double)
        switch level {
        case .high:
            bounds = (segments[2], segments[3], cumulative[0], cumulative[1])
        case .elevated:
            bounds = (segments[1], segments[2], cumulative[1], cumulative[2])
        case .moderateLow:
            bounds = (segments[0], segments[1], cumulative[2], cumulative[3])
        case .low:
            bounds = (0, segments[0], cumulative[3], cumulative[4])
        }
        let lower = bounds.0
        let upper = bounds.1
        let clamped = min(max(stress, lower), upper)
        let ratio = upper > lower ? (upper - clamped) / (upper - lower) : 0
        return bounds.2 + ratio * (bounds.3 - bounds.2)
    }

    private func band(width: CGFloat) -> some View {
        let colors = AppStatusScale.colors
        let total = AppStatusScale.weights.reduce(0, +)
        let widths = AppStatusScale.weights.map { CGFloat($0 / total) * width }
        let levelIndex: Int = switch presentation.level {
        case .high: 0
        case .elevated: 1
        case .moderateLow: 2
        case .low: 3
        case nil: 3
        }
        return ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                ForEach(Array(widths.enumerated()), id: \.offset) { index, segmentWidth in
                    Rectangle()
                        .fill(colors[index])
                        .frame(width: max(0, segmentWidth))
                }
            }
            .frame(height: 13)
            .clipShape(Capsule())
            .opacity(presentation.bandPosition == nil ? 0.25 : 1)
            if let fraction = markerFraction(level: presentation.level) {
                Circle()
                    .fill(Color(.systemBackground))
                    .frame(width: 20, height: 20)
                    .overlay(Circle().strokeBorder(colors[levelIndex], lineWidth: 3))
                    .shadow(color: .black.opacity(0.18), radius: 3, x: 0, y: 1)
                    .offset(x: CGFloat(fraction) * max(0, width - 20))
            }
        }
        .frame(height: 20)
    }
}
