import SwiftUI

struct MetricRing: View {
    let text: String
    let progress: Double
    let title: String
    let caption: String
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// B1：AX3 起封顶后的数值（≈31.5pt）已小于该档正文（40pt），
    /// 环里「焦点数字」比正文还小，环只剩空壳——降级为「数值 + 等级词 + 横向进度条」。
    /// AX3 以下（含默认档 / AX1 / AX2）一律走原环布局，视觉零变化。
    private var isDegraded: Bool {
        dynamicTypeSize >= .accessibility3
    }

    var body: some View {
        if isDegraded {
            degradedBody
        } else {
            ringBody
        }
    }

    // MARK: - 原环布局（默认档 / AX1 / AX2）

    private var ringBody: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.07), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: max(0, min(1, progress)))
                    .stroke(
                        AngularGradient(
                            colors: [tint.opacity(0.45), tint, tint.opacity(0.75)],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(0.3), radius: 6)
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.8),
                        value: progress
                    )
                MetricRingValue(text: text, title: title)
            }
            // A0：同 ScoreRing —— minWidth/minHeight 无上限，父 HStack 的余量全给了这个可伸缩方形，
            // 环框被撑到约 167 × 167（基准 108，直径 1.55 倍，10pt 线宽占比从 9.3% 掉到 6.0%）。
            // 改回显式宽高，恢复原直径与原线宽比例。
            .frame(width: 108, height: 108)
            // A1 + A2 复检：封顶只到「环 + 环内数值 + 环内 title」为止。
            // 环内 title（「睡眠时长」「睡眠质量」）是数值的属性词，与被封顶的数值同处一个视觉单元；
            // 而 caption 传进来的是**句子**（「目标 7.5 小时」「入睡后实际睡着占比」），
            // 按 A2 判据必须出笼，自由放大到 AX5。
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - B1：AX3+ 降级布局

    /// 「数值 + 等级词（环内 title，如「睡眠时长」）」→ 满宽横向进度条 → 说明（caption 句子）。
    /// 等级词与说明不封顶，自由放大到 AX5；只有数值沿用封顶子视图。
    private var degradedBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                MetricRingNumber(text: text)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                Text(title)
                    .font(.body)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            degradedBar
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    /// 满宽横向进度条：高 8pt，底 `primary.opacity(0.07)`，进度 `tint`，圆头。
    private var degradedBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.07))
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, geo.size.width * max(0, min(1, progress))))
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.8),
                        value: progress
                    )
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// P1：`@ScaledMetric` 读的是**自己被施加位置**的环境，同一视图体内写的 `.dynamicTypeSize` 管不到它
/// （实测封顶内外渲染宽度完全一致）。把「数值 + 属性词」抽成子视图，让父视图把封顶施加在它身上，
/// 26pt 才会在 AX1 下真的收敛（实测 31.5pt，且 AX1 / AX5 同值 = 已封顶），而不是 37.9pt。
private struct MetricRingValue: View {
    let text: String
    let title: String

    var body: some View {
        VStack(spacing: 0) {
            MetricRingNumber(text: text)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

/// B1：数值封顶子视图 —— 环布局与降级布局复用同一个子视图，封顶档（xxxLarge）语义不变：
/// 环布局的封顶由父级 ZStack 施加，降级布局在用法处施加 `.dynamicTypeSize(...xxxLarge)`。
private struct MetricRingNumber: View {
    let text: String

    @ScaledMetric(relativeTo: .title2) private var valueSize: CGFloat = 26

    var body: some View {
        Text(text)
            .font(.system(size: valueSize, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}

// configured by qoder