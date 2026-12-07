import SwiftUI
import UIKit

/// 原型（prototype/）设计系统色板。
/// 取自 docs/ 下 53 张截图还原的 base.css :root 变量，作为全 App 唯一视觉色源。
/// 文字与分割线全部改用系统语义色，跟随浅色 / 深色模式自动切换。
enum AppPalette {
    /// 按浅色 / 深色分别给值的动态颜色。
    static func adaptive(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(uiColor: UIColor { trait in
            let value = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: value.0, green: value.1, blue: value.2, alpha: 1)
        })
    }

    /// 带透明度的自适应色（深色卡片上的白色描边等）。
    static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    static let ink = Color(uiColor: .label)                       // 主文字
    static let ink2 = Color(uiColor: .secondaryLabel)            // 次级文字
    static let ink3 = Color(uiColor: .tertiaryLabel)             // 辅助文字
    static let ink4 = Color(uiColor: .quaternaryLabel)           // 最弱文字 / 占位
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let line = Color(uiColor: .separator)
    static let line2 = Color(uiColor: .tertiarySystemFill)

    static let green = Color(red: 0.475, green: 0.788, blue: 0.557)     // #79C98E 状态优秀
    static let greenDeep = Color(red: 0.306, green: 0.663, blue: 0.455) // #4EA974
    static let greenSoft = adaptive(
        light: (0.906, 0.961, 0.925),   // #E7F5EC
        dark: (0.114, 0.196, 0.145)     // #1D3225
    )
    static let lav = Color(red: 0.553, green: 0.565, blue: 0.894)       // #8D90E4 状态正常
    static let purple = Color(red: 0.424, green: 0.353, blue: 0.851)    // #6C5AD9 睡眠主色
    static let purpleSoft = Color(red: 0.929, green: 0.910, blue: 0.988) // #EDE8FC
    static let orange = Color(red: 0.969, green: 0.608, blue: 0.384)    // #F79B62 注意压力
    static let pink = Color(red: 0.933, green: 0.431, blue: 0.533)      // #EE6E88 压力过载
    static let teal = Color(red: 0.482, green: 0.827, blue: 0.769)      // #7BD3C4
    static let sky = Color(red: 0.341, green: 0.749, blue: 0.902)       // #57BFE6
    static let red = Color(red: 0.941, green: 0.404, blue: 0.494)       // #F0677E

    /// 语义身份色（S1）：水 / 睡眠 / 咖啡因三个核心概念全库各只有一个值。
    /// 打卡页、行动页概览卡、饮品选择器、容量弹窗一律引用这里，不再各写一份
    /// Color(red:)——否则用户从行动页饮水卡点进打卡页，「同一个水」会换颜色。
    /// 打卡页水蓝（最饱和的一版）作为「水」的基准值。
    static let water = Color(red: 0.282, green: 0.663, blue: 0.973)     // #48A9F8
    /// 水的按钮底：白字 16pt semibold 属大字（线 3:1），此值实测 4.1:1，深浅模式同值。
    static let waterDeep = Color(red: 0.165, green: 0.500, blue: 0.820) // #2A80D1
    /// 睡眠环 / 图形用紫（行动页睡眠卡原值，四套里取这一版作唯一值）。
    static let sleep = Color(red: 0.482, green: 0.420, blue: 1.0)       // #7B6BFF
    /// 咖啡棕（打卡页 / 饮品选择器原值，令 teaBrown 废弃）。
    static let coffee = Color(red: 0.663, green: 0.455, blue: 0.310)    // #A9744F

    /// 文字专用语义色（P1-10）：上面的原色在浅色白卡上只有 1.76–3.02:1，直接当文字前景不达标。
    /// 这里按同一色相给出「浅色=加深版（白底实测 ≥4.6:1）/ 深色=原色或提亮版（暗底实测 ≥4.6:1）」，
    /// 由 adaptive 自动跟随外观。图标 / 背景 / 进度条仍用上面的原色，视觉风格不变。
    static let greenText = adaptive(light: (0.303, 0.503, 0.355), dark: (0.475, 0.788, 0.557))     // #4D805B / #79C98E
    static let greenDeepText = adaptive(light: (0.236, 0.512, 0.351), dark: (0.306, 0.663, 0.455)) // #3C835A / #4EA974
    static let lavText = adaptive(light: (0.427, 0.437, 0.691), dark: (0.553, 0.565, 0.894))       // #6D6FB0 / #8D90E4
    static let purpleText = adaptive(light: (0.424, 0.353, 0.851), dark: (0.523, 0.464, 0.877))    // #6C5AD9 / #8576E0
    static let orangeText = adaptive(light: (0.641, 0.402, 0.254), dark: (0.969, 0.608, 0.384))    // #A36741 / #F79B62
    static let pinkText = adaptive(light: (0.724, 0.334, 0.413), dark: (0.933, 0.431, 0.533))      // #B95569 / #EE6E88
    static let tealText = adaptive(light: (0.289, 0.496, 0.462), dark: (0.482, 0.827, 0.769))      // #4A7F76 / #7BD3C4
    static let skyText = adaptive(light: (0.224, 0.491, 0.591), dark: (0.341, 0.749, 0.902))       // #397D97 / #57BFE6
    static let redText = adaptive(light: (0.745, 0.320, 0.391), dark: (0.941, 0.404, 0.494))       // #BE5264 / #F0677E
    static let yellowText = adaptive(light: (0.559, 0.447, 0.000), dark: (1.000, 0.800, 0.000))    // #8E7200 / #FFCC00
    static let blueText = adaptive(light: (0.000, 0.442, 0.926), dark: (0.064, 0.511, 1.000))      // #0071EC / #1082FF
    /// S1 身份色的文字变体：水 / 睡眠 / 咖啡因作为 11pt 小字前景时的达标档。
    static let waterText = adaptive(light: (0.180, 0.478, 0.647), dark: (0.282, 0.663, 0.973))     // #2E7AA5 / #48A9F8
    static let sleepText = adaptive(light: (0.345, 0.290, 0.784), dark: (0.549, 0.502, 1.000))     // #584AC8 / #8C80FF
    static let coffeeText = adaptive(light: (0.545, 0.365, 0.240), dark: (0.722, 0.529, 0.396))    // #8B5D3D / #B88765
    /// 情绪七级色带里的黄绿 / 薄荷两档文字变体（浅色白卡 ≥4.6:1，深色底 ≥6:1）。
    static let limeText = adaptive(light: (0.396, 0.495, 0.132), dark: (0.600, 0.750, 0.200))      // #657E22 / #99BF33
    static let mintText = adaptive(light: (0.000, 0.521, 0.420), dark: (0.000, 0.720, 0.580))      // #00856B / #00B894

    /// 页面模块底色（浅色模式），深色模式统一压暗。
    static let toneWhite = adaptive(
        light: (0.973, 0.980, 0.976),   // #F8FAF9
        dark: (0.110, 0.110, 0.118)     // #1C1C1E
    )
    static let toneMint = adaptive(
        light: (0.918, 0.965, 0.937),   // #EAF6EF
        dark: (0.086, 0.141, 0.110)
    )
    static let toneLavender = adaptive(
        light: (0.937, 0.918, 0.988),   // #EFEAFC
        dark: (0.118, 0.106, 0.176)
    )
    static let tonePeach = adaptive(
        light: (1.0, 0.949, 0.925),     // #FFF2EC
        dark: (0.157, 0.110, 0.090)
    )

    /// 卡片阴影：浅色为极淡投影，深色加重以在纯黑底上分层。
    static let cardShadow = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.black.withAlphaComponent(0.45)
            : UIColor(red: 0.149, green: 0.196, blue: 0.173, alpha: 0.045)
    })

    /// 行动页卡片底色：浅色仍是系统白卡；深色与睡眠 / 健身深色卡完全同色，
    /// 避免同一页出现两种深浅不同的深灰。
    static let actionCard = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.106, green: 0.133, blue: 0.118, alpha: 1)
            : UIColor.secondarySystemGroupedBackground
    })
}

/// App 内夜间模式：跟随系统 / 浅色 / 深色。
/// 设置页写入 UserDefaults（key: `healthy.appearance`），根视图据此设置窗口外观。
enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    /// nil 表示跟随系统，不强制覆盖。
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    static let storageKey = "healthy.appearance"

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension View {
    /// App 内夜间模式：统一走窗口级 overrideUserInterfaceStyle。
    /// 不再使用 preferredColorScheme——它的 nil（跟随系统）不会把窗口外观真正
    /// 重置回系统设置，导致「深色 → 跟随系统」后界面仍停留在深色。
    /// 窗口级外观还能让 sheet / 弹层跟着一起切换。
    func appAppearance(_ appearance: AppAppearance) -> some View {
        modifier(AppAppearanceModifier(appearance: appearance))
    }
}

private struct AppAppearanceModifier: ViewModifier {
    let appearance: AppAppearance

    func body(content: Content) -> some View {
        content
            // 0 尺寸宿主视图只负责把外观写到窗口，不参与布局。
            .background(AppAppearanceHost(appearance: appearance).frame(width: 0, height: 0))
    }
}

private struct AppAppearanceHost: UIViewRepresentable {
    let appearance: AppAppearance

    func makeUIView(context: Context) -> AppAppearanceWindowView {
        AppAppearanceWindowView(appearance: appearance)
    }

    func updateUIView(_ uiView: AppAppearanceWindowView, context: Context) {
        uiView.apply(appearance)
    }
}

/// 把 App 内选择的外观写到所在窗口（以及同场景的其它窗口），
/// 保证 sheet、弹窗、键盘之外的呈现层与页面外观一致。
final class AppAppearanceWindowView: UIView {
    private var appearance: AppAppearance

    init(appearance: AppAppearance) {
        self.appearance = appearance
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply(appearance)
    }

    func apply(_ appearance: AppAppearance) {
        self.appearance = appearance
        let style = appearance.interfaceStyle
        window?.overrideUserInterfaceStyle = style
        // 同场景下可能还有独立的浮层窗口（弹窗 / 提示），一并统一。
        window?.windowScene?.windows.forEach { other in
            guard other !== window else { return }
            other.overrideUserInterfaceStyle = style
        }
    }
}

/// 全 App 字号 token。P1-9：语义字体随系统 Dynamic Type 自动缩放，绝不能用写死 pt 的
/// Font.system(size:) 承载正文 / 标签；原型定量档只保留给「必须固定尺寸」的展示数字。
enum AppType {
    // MARK: 语义字体（自动响应辅助字号）
    /// 页面标题：原型 27pt → .title(28)，随辅助字号放大。
    static let pageTitle = Font.title
    /// 卡片标题：原型 17pt → .headline(17)，随辅助字号放大。
    static let cardTitle = Font.headline
    /// 大数值：原型 32pt → .largeTitle(34)，随辅助字号放大。
    static let bigValue = Font.largeTitle
    /// 指标值：原型 25pt → .title2(22)，随辅助字号放大。
    static let metricValue = Font.title2
    /// 正文：原型 13.5pt → .subheadline(15)，随辅助字号放大。
    static let body = Font.subheadline
    /// 辅助文字：原型 12.5pt → .footnote(13)，随辅助字号放大。
    static let small = Font.footnote
    /// 最小文字：原型 11.5pt → .caption2(11)，随辅助字号放大。
    static let tiny = Font.caption2

    // MARK: 补齐缺口（P1-9，见 .design/TYPE_SCALE.md §1.C）
    /// 12pt。日期副行、说明小字。
    static let caption = Font.caption
    /// 16pt。圆形按钮图标、行内标题。
    static let callout = Font.callout
    /// 20pt。时间大字、页内小节标题。
    static let sectionTitle = Font.title3
    /// 17pt regular。**注意：不是 `AppType.body`（那是 15pt 的 .subheadline）。**
    static let paragraph = Font.body

    /// 带 design 的语义档：`.system(style, design: .rounded).weight(weight)`。
    /// 大数值场景请优先用它，而不是 `display(34)` —— 后者不随辅助字号缩放。
    static func rounded(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .rounded).weight(weight)
    }

    /// 全 App 大数值统一字体：SF Rounded + Bold，层级差异只体现在字号上。
    /// 调用方若承载正文语义，请用 @ScaledMetric 包装 size 后再传入，避免辅助字号失效。
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }
}

/// 所有页面统一使用系统分组背景：浅色为浅白灰、深色为纯黑。
enum AppScreenTone {
    case white
    case mint
    case lavender
    case peach

    var color: Color { Color(uiColor: .systemGroupedBackground) }
}

enum AppTheme {
    /// P2 圆角刻度：R8 / R12 / R20 三档按角色取用，禁止再出现 9/10/14/16/24 等孤立值。
    /// R8：日历格、小数值框图标、气泡等小控件；R12：图标底、按钮、内联卡片。
    static let radius8: CGFloat = 8
    static let radius12: CGFloat = 12
    /// R20：常规内容卡片。
    static let radius20: CGFloat = 20
    /// B5：卡片圆角从 22 收到 R20 刻度档（用户已批准，全 App 生效）；新代码请用 radius8/12/20。
    static let cornerRadius: CGFloat = 20

    static let cardShadow = AppPalette.cardShadow
    /// P2 阴影收敛：原 22pt/offset6 的长列表重绘成本高，减弱为极浅的 8pt/offset2。
    static let cardShadowRadius: CGFloat = 8
    static let cardShadowY: CGFloat = 2

    /// 原型卡片内边距 20px。
    static let cardPadding: CGFloat = 20
    /// B5：卡片左右外边距 20 → 16，与 Today 页 `.padding(.horizontal, 16)` 统一（用户已批准）。
    static let cardMargin: CGFloat = 16
}

struct AppCardModifier: ViewModifier {
    var padding: CGFloat = AppTheme.cardPadding
    var background: Color = Color(.secondarySystemGroupedBackground)

    func body(content: Content) -> some View {
        content
            .padding(padding)
            // 浅色模式下 secondarySystemGroupedBackground 即纯白，深色模式保留系统自适应。
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
            // 原型卡片无描边，仅极浅阴影（已减弱，避免长列表重绘光栅化高成本）。
            .shadow(
                color: AppTheme.cardShadow,
                radius: AppTheme.cardShadowRadius,
                x: 0,
                y: AppTheme.cardShadowY
            )
    }
}

extension View {
    func appCard(
        padding: CGFloat = AppTheme.cardPadding,
        background: Color = Color(.secondarySystemGroupedBackground)
    ) -> some View {
        modifier(AppCardModifier(padding: padding, background: background))
    }

    /// 卡片滚动渐显。原先还叠加 scaleEffect：滚动时每张卡都要重新做几何计算
    /// 并重新光栅化 22pt 阴影，是长列表掉帧的主要来源。这里只保留纯合成的
    /// opacity 过渡，视觉上仍是「进入视口时轻微淡入」。
    func cardScrollEffect() -> some View {
        scrollTransition(.interactive, axis: .vertical) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.9)
        }
    }

}

/// 原型页面底色为模块纯色，不再叠加系统强调色的径向渐变。
struct AppScreenBackground: View {
    var tone: AppScreenTone = .white

    var body: some View {
        tone.color.ignoresSafeArea()
    }
}

struct AppSectionHeader: View {
    let title: String
    let icon: String
    let tint: Color
    var trailing: AnyView? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.12), in: Circle())
            Text(title)
                .font(.headline)
            Spacer()
            if let trailing {
                trailing
            }
        }
    }
}

struct ChartCallout: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .font(index == 0 ? .caption2.weight(.semibold) : .caption2)
                    .foregroundStyle(index == 0 ? Color.primary : Color.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: AppTheme.radius8, style: .continuous)
        )
        // P2：浮层用阴影表达层级，与描边二选一，不再叠加 strokeBorder。
        .shadow(color: .black.opacity(0.12), radius: 6, x: 0, y: 3)
    }
}

struct ChartCalloutOverlay: View {
    let lines: [String]
    let anchor: CGPoint
    let containerSize: CGSize

    var body: some View {
        let halfWidth: CGFloat = 80
        let x = min(
            max(anchor.x, halfWidth + 4),
            max(halfWidth + 4, containerSize.width - halfWidth - 4)
        )
        let y = anchor.y > 72 ? anchor.y - 46 : anchor.y + 46
        ChartCallout(lines: lines)
            .fixedSize()
            .position(
                x: x,
                y: min(max(y, 28), max(28, containerSize.height - 28))
            )
            .allowsHitTesting(false)
            .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }
}
