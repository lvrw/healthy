import SwiftUI

/// 原型中「洞察」不是独立主标签，而是「行动」页顶部与「行动」并列的子页签。
enum ActionSection: String, CaseIterable, Sendable {
    case actions
    case insights

    var title: String {
        switch self {
        case .actions: return "行动"
        case .insights: return "洞察"
        }
    }
}

/// 原型 .page-head 标题式子页签：选中项加粗深色，未选中灰色，右侧绿色 sparkle 图标。
/// 选中态只靠字重 + 色深表达，不用字号差——双基准 @ScaledMetric 在辅助字号下会让
/// 两个 tab 的宽度抖动（切换时整行重排），且 24～27 的 3pt 差值在放大后并不构成层级。
struct ActionInsightHeader: View {
    @Binding var selection: ActionSection

    /// 单一基值 27：与原先选中态完全一致，默认字号视觉零变化。
    @ScaledMetric(relativeTo: .title) private var tabSize: CGFloat = 27

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            ForEach(ActionSection.allCases, id: \.self) { section in
                let isActive = selection == section
                Button {
                    selection = section
                } label: {
                    Text(section.title)
                        .font(.system(size: tabSize,
                                      weight: isActive ? .bold : .semibold))
                        .foregroundStyle(isActive ? AppPalette.ink : AppPalette.ink3)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isActive ? [.isSelected] : [])
            }
            Image(systemName: "sparkle")
                .font(AppType.callout.weight(.bold))
                .foregroundStyle(AppPalette.greenDeep)
                .accessibilityHidden(true)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }
}

/// 行动主标签容器：复用现有 ActionView / InsightsView 及其数据链路，
/// 仅按原型把两者合并到同一个主标签下。
struct ActionHubView: View {
    @State private var section: ActionSection = .actions

    var body: some View {
        VStack(spacing: 0) {
            ActionInsightHeader(selection: $section)
            Group {
                switch section {
                case .actions:
                    ActionView(showsNavigationTitle: false)
                case .insights:
                    InsightsView(showsNavigationTitle: false)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(AppScreenBackground(tone: .mint))
    }
}
