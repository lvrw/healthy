import SwiftUI

/// 卡级空态统一组件（S4）：页有数据、单卡缺时的统一提示。
/// 图标 + 一句话，默认类型尺寸下整条 44pt 封顶；辅助字号下随系统放大（内容不裁切）。
/// 页级空态（整页无数据）仍用 ContentUnavailableView，不走这里。
struct CardEmptyHint: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(AppType.callout.weight(.semibold))
                .foregroundStyle(AppPalette.ink3)
                .accessibilityHidden(true)
            Text(text)
                .font(AppType.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
        .accessibilityElement(children: .combine)
    }
}
