# 首页头图 + 身体年龄 重设计方案

> 纯方案文档，未改任何业务代码。设备口径 iPhone 15 Pro Max 430×932（内容宽 398）。
> 全部方案遵守：只动 UI 层；色值只用 `AppPalette` / `AppType` / `AppScreenTone` 现有 token；
> 字号规则全程按 `.design/TYPE_SCALE.md`（语义档 → `@ScaledMetric` 非档位数值 → 数值单元封顶
> `xxxLarge` 且必须抽子视图才生效 → 句子出笼 → 环/几何不随字号放大）。
> 所有渲染宽度余量标「待实测」（按 §7.5 三态标注纪律，不许拍脑袋给精确值）。

---

## 〇、先答两个附加问题

### ① 悬浮按钮的去留与位置

**建议：三个方案（H1 除外见各案说明）都顺势取消悬浮圆按钮，改成导航栏 `ToolbarItem`。**

理由：
1. 悬浮圆按钮的存在理由是「沉浸式头图上没有导航栏」。头图一旦退场（H2/H3），它就失去了锚点，
   变成悬在内容上的孤岛——位置、层级、滚动行为都要自己重新定义一遍。
2. 系统导航栏按钮自带：毛玻璃材质（深浅模式自动成立，不用再管 `Color.primary.opacity(0.10)`
   在什么背景上够不够识别——A6 那次 1.1:1 的坑）、`windowTopSafeInset` 兜底逻辑可以整体删除
   （TodayView:196-204）、VoiceOver 焦点顺序天然正确。
3. 刷新 + 设置两个按钮走 `.topBarTrailing`，刷新态 `ProgressView` 直接替换 `Image`，逻辑不变。

```swift
// H2/H3 通用的导航栏写法（替代 heroActions + heroActionButton，约 45 行换 12 行）
.toolbar {
    ToolbarItem(placement: .topBarTrailing) {
        Button { refreshAll() } label: {
            if isRefreshingAll { ProgressView().controlSize(.small) }
            else { Image(systemName: "arrow.clockwise") }
        }
        .accessibilityLabel("刷新健康数据")
    }
    ToolbarItem(placement: .topBarTrailing) {
        Button { showSettings = true } label: { Image(systemName: "gearshape") }
            .accessibilityLabel("设置")
    }
}
```

触控目标：导航栏按钮系统保证 ≥44pt 命中区，与 HIG 一致，不再需要手动
`.frame(minWidth:44, minHeight:44)` 补偿。

### ② `HeroBottomCurve` 曲线 mask 废不废弃

**彻底废弃。** 理由：
1. 它存在的唯一理由是「让渐变头图的底边与内容区有个柔和衔接」。头图退场后它没有任何衔接对象。
2. 它是本轮「丑」反馈里最「AI 模板」的元素（装饰性曲线 + 零信息），且它已经连续两次引发返工：
   A5（下凸量 26→16 的间距重算）、A4（AX 三档高度都要带着它重算）。留着它等于留着这个维护负担。
3. 类型上它是 `private struct`，只被 `heroHeader` 一处引用，删除是干净的——连同
   `HeroAuroraArt` 的装饰层一起删，不产生死代码。

**唯一例外**：H1（信息化头图）若保留沉浸背景，底部曲线也一并删——沉浸背景改用
「渐变到底后平直接白」，比曲线衔接更克制、更不挑字号档。

---

## 一、首页头图 · 三个方向

### H1 · 信息化头图：「状态即头图」

一句话：**头图不再是装饰画，状态大字直接住进头图，头图底部嵌入真实数据行。**

结构（自上而下）：

| 区块 | 内容 | 尺寸档 |
|---|---|---|
| 顶部 | 保留 `ignoresSafeArea` 沉浸背景（Aurora 渐变**只留顶层单色过渡**，删 3 团 RadialGradient、删 3 层装饰环、删曲线 mask），刷新/设置仍悬浮在右上（H1 保留悬浮按钮，因为沉浸背景还在） | 悬浮钮沿用现有 36 视觉/44 命中 |
| 头图主体 | `StatusBannerView(.hero)` 原样上移进头图：问候语 → 状态大字 32pt（`@ScaledMetric @.title`，已有）→ 四段状态条 → 分数行 | 头图总高收为 176（AX 132/100，**待实测**） |
| 头图底部数据行（新增） | 一行两格：「今日步数 N」（来自 `DailyMetrics.steps`）＋「HRV N ms」（来自 `hrvSDNN ?? hrvLatest`），各配一条 48pt 高迷你 sparkline（复用 `trendChart` 逻辑抽成 `MiniSparkline`） | 数值 `AppType.rounded(.title2)`，说明 `AppType.tiny` |
| 下方内容 | `trendCard` 与头图数据行**信息重复**，需降级：trendCard 只保留 7 天曲线+均值注（删掉两个大数值行，数值身份已让给头图） | — |

配色：Aurora 渐变减法保留（薄荷→页面白单色过渡，深色走现有 `topTint/midTint` 深色档）；
步数/HRV 分别用 `AppPalette.green` / `AppPalette.teal` 线条。
差异点：Apple 健康首屏是「收藏夹小卡阵」，这里是「一条沉浸背景上的状态宣言 + 两条真实曲线」，
信息量是三案最高。

- 优点：装饰全部退场、头图有信息、首屏价值密度最高；「丑」的直接来源（三团光斑 + 环 + 曲线）全删。
- 缺点 / 风险：**改动面最大**——头图与 trendCard 的信息重复必须一起解决，牵连 `trendCard`
  结构调整；步数数据在清晨可能是 0 或 nil，空值时数据行显示「—」的样式要设计；
  头图内组件多，AX 三档高度的收放规则要重新定（196→176 的每档内含物都要核）。
- 成本：`TodayView.swift` heroHeader 重排 + HeroAuroraArt 精简 ≈ −60/+50；
  抽 `MiniSparkline` ≈ +40；`StatusBannerView.swift` hero 样式上移微调 ≈ 30；
  `trendCard` 降级 ≈ 40。**合计 ≈ 220 行、2 个文件 + 1 个新小组件。**

### H2 · 极简化：「系统导航栏 + 卡片流」

一句话：**删掉整个沉浸头图，回到 Apple 健康式的标准布局，状态横幅成为第一张白卡。**

结构（自上而下）：

| 区块 | 内容 | 尺寸档 |
|---|---|---|
| 导航栏 | 恢复系统导航栏（删 `.toolbar(.hidden)`），`navigationTitle("今日")` `.large`；刷新+设置进 toolbar | — |
| 第一张卡 | `StatusBannerView` 改为卡片内联样式（用现有 `.inline` 样式 + `appCard()` 包裹 + 右上 `ConfidenceBadge`），整卡可点进压力详情，右上 chevron | 状态大字 32pt（沿用 `@ScaledMetric @.title`）；其余全是语义档 |
| 其余 | trendCard / adviceCard / 指标详情 / 分组卡原样不动，与状态卡同 16 边距同 R20 圆角 | — |

配色：`AppScreenTone.white` 纯分组背景 + 白卡，零渐变零装饰；状态色只出现在
状态大字与四段条上（`presentation.level?.tint`）。
差异点：与 Apple 健康「今日」页同构——这既是优点（用户学习成本为零、最冷静）也是缺点
（页头身份感最弱，产品自己的性格少）。

- 优点：成本最低；`HeroAuroraArt` / `HeroBottomCurve` / `heroHeight` 三档逻辑 /
  `windowTopSafeInset` 兜底全删，**一次性清掉 5 个历史返工点**；AX 档表现最好
  （无固定高度容器，Dynamic Type 全自动）。
- 缺点 / 风险：视觉上「泯然众人」；用户若想要一点产品个性，这版交出去大概率收到
  「太素了」的第二轮反馈。
- 成本：删 `HeroAuroraArt` + `HeroBottomCurve` + `heroHeight` + `heroActions` +
  `heroActionButton` ≈ −150；新增 toolbar + 状态卡包裹 ≈ +35；`StatusBannerView`
  hero→卡片化复用 inline ≈ 20。**合计 ≈ 165 行、2 个文件。**

### H3 · 一行式页头 + 状态色卡（我的推荐）

一句话：**页头收成「问候 + 日期」一行字，状态升级为一张随状态变软底色的第一卡——
让颜色干活，而不是让装饰干活。**

结构（自上而下）：

| 区块 | 内容 | 尺寸档 |
|---|---|---|
| 页头一行（非沉浸） | 左：「早上好/下午好/晚上好」（`AppType.cardTitle`）＋「10月26日 星期六」（`AppType.small` + `.secondary`）两行左对齐；右：刷新+设置 toolbar 按钮（删 `.toolbar(.hidden)`，导航栏空标题透明） | 全语义档，无固定高度 |
| 第一张卡 · 状态色卡 | `appCard()` 但底色换成 `presentation.level?.tint.opacity(0.10)`（沿用 App 内 ConfidenceBadge/factorRow 已验证的 0.12 软底模式，0.10 更收敛，**深浅两档待实测**）；卡内：状态大字 32pt 左对齐（`@ScaledMetric @.title`）+ 四段状态条通栏 + 分数行 + chevron；整卡可点进压力详情 | 数值单元（大字+属性词）封顶 `xxxLarge` 子视图（复用现有 `stateWordSize` 声明）；分数行/chevron 是句子，出笼 |
| 其余 | trendCard / adviceCard / 指标详情 / 分组卡原样不动 | — |

配色：页面本体回到 `AppScreenTone.white` + 白卡；唯一的「彩色面积」来自状态卡软底，
且颜色有语义（绿=优秀、橙=注意、粉=过载）——状态一眼可读，这是 H2 给不了的。
`HeroAuroraArt` / `HeroBottomCurve` / 悬浮按钮全删。
差异点：Apple 健康不用「整卡变色」表达状态（只用小色点），本 App 的四段状态条本来就是
彩色语言，把卡底接进同一语言是顺理成章的差异点；若嫌整卡变色吵，可退为「卡左缘 4pt 状态色条」
——但左色条是禁物清单里的 AI 模板味，**不要选它**。

- 优点：信息一行可达、状态语义进颜色、页头轻；删掉沉浸头图后滚动行为回到标准
  （下拉刷新/toolbar 毛玻璃都是系统行为）；成本介于 H1/H2 之间。
- 缺点 / 风险：状态差（粉/橙）时整卡偏暖可能太吵——缓解：opacity 压到 0.10，
  文字仍用 `ink` 不用 tint；深色模式下 0.10 软底与 `#1C1C1E` 卡底的层次**待实测**。
- 成本：删减同 H2（≈ −150），页头行 +25，状态卡底色/左对齐改造 +35（`StatusBannerView`
  加一个 `.card` 样式 case）。**合计 ≈ 200 行、2 个文件。**

### 头图三案对比

| | H1 信息化 | H2 极简 | H3 状态色卡 ★ |
|---|---|---|---|
| 装饰残留 | 一层单色渐变 | 零 | 零（颜色=语义） |
| 首屏信息量 | 最高 | 中 | 高 |
| AX/动态字体风险 | 高（固定高度容器+内嵌组件多） | 最低 | 低 |
| 与 trendCard 关系 | 必须连带降级 | 不动 | 不动 |
| 成本 | ≈220 行 | ≈165 行 | ≈200 行 |
| 产品个性 | 强 | 弱（像 Apple 健康） | 中强 |

---

## 二、身体年龄 · 三个方向

### B1 · 对比式：「实际 vs 身体」双数字对峙

一句话：**两个年龄并排对峙，差值徽章是唯一主角，彩虹环退场，影响项改成横向贡献条。**

结构（自上而下）：

| 区块 | 内容 | 尺寸档 |
|---|---|---|
| 对比主卡 | 左「实际年龄 30.0」（数值 `AppType.rounded(.largeTitle)` 语义档 + `.secondary`）｜中间差值徽章「−1.6 岁」（`AppType.cardTitle` + `gapColor.opacity(0.12)` 软底胶囊 + `arrow.down`）｜右「身体年龄 28.4」（同档 + `ink`） | 数值单元（三块）封顶 `xxxLarge` 子视图；`xxxLarge` 下 34→40，两数字+徽章整行宽 ≈ 250–290pt vs 卡内 358（**待实测**）；AX 档用 `ViewThatFits` 降级为上下堆叠 |
| 差值 gauge | 半环（180°，直径 ≈ 140 固定常量，**不随字号放大**，§7.4 纪律）：弧从 −5 岁到 +5 岁，marker 在差值位置，单色 `gapColor` 而非彩虹渐变 | 高度只占 75，比 236 全环省屏 |
| speedCard | 原样保留（衰老速度 + 分段标尺 + 解读） | 原样 |
| factorsCard 改造 | 每行：图标 + 名称 + **横向贡献条**（中点=0，右伸=加岁用 `orange`、左伸=减岁用 `green`，长度∝|years|，最大 |years| 归一）+ 行尾 ±x.x 岁 | 条是几何，固定高 6；数值 `AppType.small` 语义档 |
| disclaimerCard | 原样 | — |

配色：删除 8 段 `AngularGradient` 彩虹环（本页「丑」的最大单一来源）；语义色只留
green/orange 正负两个方向。
- 优点：叙事最清楚（对比是「身体年龄」这个概念最自然的表达）；贡献条让「各项影响」
  从数字列表升级成可视化；半环省出的屏高让 speedCard 进首屏。
- 缺点 / 风险：改造面最大；`ViewThatFits` 降级路径要写两套布局；贡献条归一化意味着
  条长是相对的（没有绝对刻度），要配一行图注「条长相对最大影响项」；半环的 ±5 岁域
  超出时会顶格，需要和 `BodyAgeScale` 一样的 clamp 文案。
- 成本：`BodyAgeDetailView` ageHero 重写 ≈ 90；`BodyAgeRingValue` → 对比组件 ≈ 50；
  半环 gauge 新组件 ≈ 45；factorRow 贡献条 ≈ 55。**合计 ≈ 240 行、1–2 个文件。**

### B2 · 单环聚焦：保守修

一句话：**保留一个环但把它从彩虹装饰环改成单色语义进度环，数字更纯粹，其余全部不动。**

结构（自上而下）：ageHero（单环）→ speedCard → factorsCard → disclaimerCard，卡片流不动。

| 区块 | 内容 | 尺寸档 |
|---|---|---|
| 单环 | 直径 236→**200 固定常量**（删内圆 212 填充，§7.4 环径纪律）；环改为：底轨 `line2` + 前景弧 = `gapColor`，进度 = gap 归一化到 −5…+5 岁半圆域（或保留全环但只做「缺口弧」暗示差值方向）；环心仍用现有 `BodyAgeRingValue`（50pt `@ScaledMetric @.largeTitle`，封顶子视图已有） | 环是图形不缩放；数值封顶 `xxxLarge` 不变 |
| 其余 | speedCard / factorsCard / disclaimer 原样 | — |

配色：删彩虹 `AngularGradient`，换 `gapColor`（green/orange）+ `line2` 轨道；
`gradientColors` 常量（BodyAgeDetailView:17）整体删除。
- 优点：成本最小；保留现有页面骨架，用户重新学习成本为零；环径收窄 + 删彩虹即已
  去掉大半「丑」感。
- 缺点 / 风险：**本质是换肤不换问题**——环本身「这个数字为什么在环里」的语义问题
  依然存在（年龄不是进度，弧长的信息含义牵强）；如果用户嫌的正是「环」这个形式，
  这案不解决。
- 成本：ageHero ≈ 45 行改动、1 个文件。**合计 ≈ 45 行。**

### B3 · 数字主角 + 差值刻度条（我的推荐）

一句话：**删环。一个 64pt 大数字当主角，差值刻度条当唯一的图形——和衰老速度标尺
用同一套视觉语言。**

结构（自上而下）：

| 区块 | 内容 | 尺寸档 |
|---|---|---|
| 主卡（无环） | ① 属性词「身体年龄」（`AppType.body` + `.secondary`）② 主数值 **28.4**（`@ScaledMetric(relativeTo:.largeTitle) = 64`，抽独立子视图 `BodyAgeHeroValue` + 封顶 `xxxLarge`——照抄现有 `BodyAgeRingValue` 的 P1 样板）+ 行尾差值徽章「少 1.6 岁」（`AppType.cardTitle` + `gapColor.opacity(0.12)` 软底胶囊）③ 一行 caption「实际年龄 30.0 岁 · 各项影响合计 −1.6 岁」（句子，出笼到 AX5） | 数值+属性词封顶 `xxxLarge`；64→74.75，「28.4」宽 ≈ 195pt（0.655em/位 × 4 位，**待实测**）≤ 卡内 358 ✓；主卡总高 ≈ 160，比现 250+ 省 ~90 |
| 差值刻度条（新） | 水平刻度 −5 … 0 … +5 岁，中点基准线，marker 在 gap 位置；复用/泛化 `BodyAgeSpeedScale`（同一枚 marker、同一套胶囊轨道，只是域从 −1x…3x 换成 −5…+5 岁）——**两个标尺上下呼应，页面有一套统一的「刻度语言」** | 几何固定高 18，不随字号缩放 |
| speedCard | 原样保留 | — |
| factorsCard | 原样保留（DisclosureGroup 展开算式这个交互是好的） | — |
| disclaimerCard | 原样 | — |

配色：删彩虹环 + `gradientColors`；页面只剩「单色大数字 + 语义色徽章 + 两条刻度」，
`AppScreenTone.peach` 背景保留。
差异点：Garmin/WHOOP 的身体年龄都用环或双数字；「大数字 + 差值标尺」在同类产品里
没有先例，而标尺语言又和本页速度卡天然成对——这是本产品自己的表达。
- 优点：删掉最大 AI 模板味（彩虹渐变环）；信息层级最干净（一眼：数字→差值→为什么）；
  首屏能同时看到主卡 + speedCard；AX 表现可控（无大几何依赖，句子出笼按 §7.3）。
- 缺点 / 风险：页面少了「环形」这种强图形记忆点，第一眼冲击力比环弱——靠 64pt
  大数字 + peach 底撑住；刻度条 ±5 岁域的 clamp 边界文案要补（复用 BodyAgeScale
  的处理方式）。
- 成本：ageHero 重写 ≈ 80；`BodyAgeHeroValue` 子视图（由 `BodyAgeRingValue` 改造）≈ 30；
  `BodyAgeSpeedScale` 泛化 + 新差值标尺 ≈ 60。**合计 ≈ 170 行、2 个文件。**

### 身体年龄三案对比

| | B1 对比式 | B2 单环聚焦 | B3 数字主角 ★ |
|---|---|---|---|
| 删彩虹渐变 | ✓ | ✓ | ✓ |
| 环的去向 | 半环 gauge | 单色进度环 | 删，换差值刻度条 |
| factors 改造 | 横向贡献条 | 不动 | 不动 |
| AX 大字号风险 | 高（双数字+两套布局） | 中（环径固定但环占屏） | 低（数值封顶+句子出笼，几何全固定） |
| 首屏能否见 speedCard | 能（半环省高） | 勉强 | 能（主卡 ~160 高） |
| 成本 | ≈240 行 | ≈45 行 | ≈170 行 |

---

## 三、推荐组合与总成本

**推荐：H3（一行式页头 + 状态色卡） + B3（数字主角 + 差值刻度条）。**

推荐理由（两条设计判断）：
1. 两处「丑」的共同根因是同一个：**用无信息的装饰（光斑/环/彩虹渐变/曲线）承担
   本应由语义色承担的表达**。H3 把颜色让给状态语义，B3 把颜色让给正负差值语义——
   两案一起做，首页和详情页的视觉语言是连贯的（软底色卡 + 单色大数字 + 刻度条）。
2. 两案都不引入任何新的几何/字号机制，全部复用 TYPE_SCALE 已验证的样板
   （`@ScaledMetric` 子视图封顶、句子出笼、几何固定），AX 返工风险最小。

| 项 | 数值 |
|---|---|
| 涉及文件 | 2 个（`TodayView.swift`、`BodyAgeDetailView.swift` + `StatusBannerView.swift` 小改） |
| 行数量级 | H3 ≈ 200 + B3 ≈ 170 ≈ **370 行**（删多增少，净约 −260） |
| 新增文件 | 0（差值标尺放在 BodyAgeDetailView.swift 内，或抽 `BodyAgeScaleView` 小组件） |
| 新增 token | 0（见 §四） |
| 必须实测的点 | ① 状态卡 0.10 软底在深色 `#1C1C1E` 上的层次；② B3 主数值 74.75pt 时「28.4」实际宽 ≤ 358；③ H3 页头在 AX 档下与 toolbar 不重叠 |
| 主要风险 | 状态差时整卡偏暖（缓解已内置）；无环后详情页第一眼冲击力下降（靠 64pt 数字 + peach 底撑） |

**备选组合**：如果想最小成本先止血——H2 + B2 ≈ 210 行，先把彩虹环和光斑删掉，
看用户反馈再决定要不要上 H3/B3。

---

## 四、token 结论

**零新增 token 是硬结论**：
- 状态卡软底 = `presentation.level?.tint.opacity(0.10)`，沿用 App 内
  ConfidenceBadge / factorRow / adviceCard 已验证的 `tint.opacity(0.12)` 软底模式；
- 差值徽章 = `gapColor.opacity(0.12)`，同上；
- 刻度条 = 复用 `BodyAgeSpeedScale` 现有渐变色（`.green/.teal/.blue/.purple/.orange`）；
- 64pt 非档位数值 = `@ScaledMetric(relativeTo:.largeTitle)` 就地声明（TYPE_SCALE §一 B 表
  明确非档位字号不进 token）。

**一条可选建议（非必须）**：若后续多处出现「差值/状态软底徽章」，可考虑在
`AppPalette` 补 `orangeSoft` / `pinkSoft`（对齐现有 `greenSoft`/`purpleSoft` 的
adaptive 双档写法），把 `tint.opacity(0.10–0.12)` 散点收敛掉——本轮不动。
