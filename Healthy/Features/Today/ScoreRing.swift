import SwiftUI

struct ScoreRing: View {
    let title: String
    let value: Double?
    let tint: Color
    let caption: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var progress: Double {
        guard let value else { return 0 }
        return max(0, min(1, value / 100))
    }

    /// B1：AX3 起封顶后的数值（40pt）已小于该档正文（40pt 边界），
    /// 132pt 环里数字只占一角、「小字装大碗」——降级为「数值 + 等级词 + 横向进度条」。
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
                    .stroke(Color.primary.opacity(0.07), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            colors: [tint.opacity(0.45), tint, tint.opacity(0.75)],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(0.35), radius: 8)
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.8),
                        value: progress
                    )
                VStack(spacing: 0) {
                    ScoreRingValue(value: value)
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            // A0：`minWidth/minHeight` 只给下限、不给上限，环里装的是 `Circle()`（Shape 无固有尺寸、
            // 可伸缩），父 `HStack(spacing:12).frame(maxWidth:.infinity)` 把余量全分给它 ——
            // 实测环框是 173 × 173（不是 132），直径涨 1.31 倍、12pt 线宽占比从 9.1% 掉到 6.9%，
            // 这就是真机上「环变得好大，而且好细」。改回显式宽高把宽高一起钉死。
            .frame(width: 132, height: 132)

            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        // A1：封顶档从 accessibility1（1.41×）收到 xxxLarge（1.18×）—— 数值本来就是页面上最大的字，
        // 1.4 倍只换来溢出与「小字装大碗」，没有可读性收益。
        // A2：caption（「较好」这类值的形容词）与被封顶的数值同属一个视觉单元，一起留在封顶内。
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    // MARK: - B1：AX3+ 降级布局

    /// 「数值 + 等级词（caption，即「较好」这类属性词）」→ 满宽横向进度条 → 说明（title）。
    /// 等级词与说明不封顶，自由放大到 AX5；只有数值沿用封顶子视图。
    private var degradedBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                ScoreRingValue(value: value)
                Text(caption)
                    .font(.body)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            degradedBar
            Text(title)
                .font(.caption)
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
                    .frame(width: max(0, geo.size.width * progress))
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

/// B1：数值封顶子视图 —— 环布局与降级布局复用同一个子视图，封顶档（xxxLarge）语义不变。
private struct ScoreRingValue: View {
    let value: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(value.map { "\(Int($0.rounded()))" } ?? "—")
            .font(AppType.rounded(.largeTitle))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .contentTransition(.numericText())
            .animation(reduceMotion ? nil : .snappy, value: value)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

#Preview {
    HStack(spacing: 24) {
        ScoreRing(title: "身体状态", value: 78, tint: .green, caption: "较好")
        ScoreRing(title: "压力", value: 42, tint: .orange, caption: "中低")
    }
    .padding()
}
