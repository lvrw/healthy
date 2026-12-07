# 全 App UI/排版/一致性盘点 · 第二轮

> 2026-12 · 只读审查，未改任何业务代码。逐页读源码（行动/洞察/趋势/健康/饮食/睡眠/对话/手表/设置/引导），不复述 A/B 组已落地项与首页 H3 / 身体年龄 B3。
> 设备口径 iPhone 15 Pro Max 430×932。对比度均按 WCAG 相对亮度公式估算，标「估算」；落地前按 TYPE_SCALE §7.5 纪律实测复核。
> 排序 = 用户可感知收益 ÷ 成本，从高到低。

---

## 全库机械指标（可复现）

```
grep -rhoE "cornerRadius: [0-9]+" Healthy/ HealthyWatch/ --include="*.swift"
→ 12种值共存：12×24、14×10、18×8、10×8、16×5、8×4、20×3、9×2、4×2、3×2、30×1、28×1
   其中偏离 AppTheme R8/R12/R20 刻度的共 27 处（14/18/10/16/9/30/28）

grep -rn "Color(red:" Healthy/Features → 39 处裸硬编码色（AppTheme.swift 之外）
   ActionView.swift 22 处 · HealthProfileView 5 处 · FitnessRingDetailView 3 处 · ActionCheckInSheet 3 处 …

foregroundStyle(.green/.orange/.pink/.blue/.purple/.indigo/.teal/Color.x)  → 53 处系统色直用

AppPalette.*Text 文字语义色（P1-10 修 P1-10 时建的整套 token）使用次数：
   greenText 2 · orangeText 3 · redText 2 · lavText/purpleText/pinkText/tealText/skyText 0
```

---

## 一致性问题（5 条）

### S1 · 语义「身份色」漂移：同一概念在不同页面是不同颜色 【建议先做 #2】

**位置**：`ActionView.swift`（sleepVitalsCard / fitnessVitalsCard / dietVitalsCard）、`ActionCheckInSheet.swift:59-63 tint`、`DrinkVolumeSheet.swift:681 coffee`、`LuckinDrinkPicker.swift:115`、`SleepDayView.swift`、`SleepCardView.swift`、`TrendsView.swift sleepChart`、`AppPalette.swift`

**现状**：
| 概念 | 出现的值 |
|---|---|
| 睡眠紫 | `Color(red:0.482,0.420,1.0)`（ActionView 睡眠卡）／`.indigo`（SleepCardView、SleepDayView 五维拆解）／`Color.indigo+Color.purple+Color.teal`（TrendsView 睡眠分期图）／`AppPalette.purple`（0.424,0.353,0.851，几乎无人用）——**四套** |
| 水蓝 | `Color(red:0.282,0.663,0.973)`（打卡页 tint）／`AppPalette.sky`（行动页饮水卡）／`Color(red:0.337,0.780,0.910)`（ActionView dietSky）——**三套** |
| 咖啡棕 | `Color(red:0.663,0.455,0.310)`（打卡页 tint、DrinkVolumeSheet、LuckinDrinkPicker 各写一遍）／`ActionView.teaBrown`（0.741,0.549,0.396）——**两套** |

**为什么成立**：AppPalette 的设计意图是「全 App 唯一视觉色源」（文件头注释原文），但睡眠/饮水/咖啡因三个核心概念的色值散在各文件里各写一份。用户从行动页饮水卡（浅 sky）点进打卡页（另一种更饱和的蓝），同一个「水」换了颜色；睡眠在首页卡、睡眠报告、趋势图里是三种紫。这直接破坏「颜色干活」的前提——颜色不再能跨页面指代同一事物。

**改成什么**：在 `AppPalette` 补 4 个语义身份色（浅/深 adaptive，文字场景配 *Text 深色档）：
`water`（打卡页 0.282,0.663,0.973 为准，最饱和的一版作主色）、`waterDeep`（按钮底/文字用）、`sleep`（四套里取一，建议 0.482,0.420,1.0 作环/图形、配 sleepText）、`coffee`（0.663,0.455,0.310，删 teaBrown 或令 teaBrown=coffee）。然后全库替换 39 处裸值中的 22+3+2 处。

**成本**：AppPalette +8 行，替换约 30 处引用，~40 行量级。
**影响面**：行动页、打卡页、饮品选择器、睡眠卡/报告、趋势睡眠图、饮品容量弹窗。纯换色不改布局，默认浅色模式下视觉变化集中在「蓝/紫/棕归一」，建议真机截图对比确认。

---

### S2 · 彩色文字对比度回潮：*Text token 建了但没人用，最重的恰好是行动页五张主卡 【建议先做 #1】

**位置**：`ActionView.swift` `ActionVitalsCard.Metric.labelColor`（睡眠/健身/饮食/饮水/咖啡因五张卡）、`ActionView.swift:256,279`（饮水「目标」/咖啡因「上限」label）、`ActionCheckInSheet.swift:428 presetGrid`（快捷按钮白字）、`ActionHubView.swift:35`（未选中 tab 硬编码灰）、`HealthProfileView.swift`（5 处裸色）

**现状**（labelColor 直接用原色当 11pt `.tiny.semibold` 文字前景，浅色卡底 ≈0.98 亮度）：

| 文字 | 色值 | 对白卡对比度（估算） | 达标线 |
|---|---|---:|---|
| 「摄入」（dietGreen 0.522,0.851,0.306） | 亮绿 | **≈1.7:1** | 4.5:1 |
| 「已喝」（AppPalette.sky） | 浅蓝 | **≈2.0:1** | 4.5:1 |
| 「今日目标/上限」（0.482,0.482,0.969） | 蓝紫 | ≈3.4:1 | 4.5:1 |
| 「锻炼」（dietOrange 1.0,0.416,0.302） | 亮橙红 | ≈2.7:1 | 4.5:1 |
| 「摄入」（teaBrown） | 棕 | ≈2.9:1 | 4.5:1 |
| 打卡页快捷按钮白字 on 水蓝底 | — | **≈2.5:1**（16pt semibold 属大字，线是 3:1） | 3:1 |

**为什么成立**：P1-10 修复时已经诊断过完全相同的病灶（「彩色直接当文字前景，浅色白卡上过亮」），并且为此建了一整套 `AppPalette.*Text`（注释写明「文字专用语义色……图标/背景/进度条仍用原色」）。但 token 落地后全库只有 7 处使用，行动页——全 App 唯一给指标 label 上彩色的地方——一处都没接。11pt 是全卡最小的字，却顶着最差的对比度，正好反在信息最密的五张卡上。

**改成什么**：
1. `ActionVitalsCard` 的 `labelColor` 一律改传 `AppPalette.greenText / skyText / orangeText / purpleText / lavText`（token 已存在，S1 新增 waterText/coffeeText 后齐装）；
2. 打卡页快捷按钮：`tint` 底色改用 `waterDeep`/`coffee`（加深一档），白字 ≥3:1（估算 coffee 现值 3.97:1 已达标，只需换水的）；
3. `ActionHubView:35` 未选中 tab 改 `AppPalette.ink3`（替换硬编码 `Color(red:0.659,…)`，顺带修复深色模式不自适应）。

**成本**：~25 行替换，无新增 token（除 S1 顺带）。
**影响面**：行动页五张卡、打卡页、行动/洞察 tab 头。深浅两模式都要截图复核——*Text 在深色档是提亮版，卡片底色也是深色，方向正确但需实测。

---

### S3 · 图表与 SectionHeader 双色板：系统色 vs AppPalette 两套词汇并存

**位置**：`TrendsView.swift`（全部 7 个图表：`Color.green/.orange` 状态/压力线、`.pink` HRV、`.blue` 静息心率、`Color.indigo/.purple/.teal` 睡眠分期、`Color.red/.blue` 血压）、`InsightsView.swift`（AppSectionHeader tint `.orange/.blue/.green/.purple`、柱图 `.teal/.orange/.gray`、心情线 `.purple`）、`DayDetailSheet.swift`（HRV 基线 `.pink`）、`SleepDayView.swift`（五维 `.indigo/.teal/.purple/.blue`）

**现状**：`AppSectionHeader` 的 tint 22 处调用里，`.indigo×7、.orange×6、.purple×5、.pink×4、.blue×4、.teal×3` 用系统色，`AppPalette.lav×5、orange×4、greenDeep×4` 用 AppPalette——同一个「节标题圆点图标」组件，两种来源混喂。趋势页全部图表是系统 Material 色，行动页状态体系是 AppPalette 四档色。

**为什么成立**：系统色有两个实际问题——① 深色模式下系统 `.green/.orange` 会提亮到另一组值，与 AppPalette 深色档不同步，同一屏（洞察页同时有系统橙 header 和 AppPalette 卡）出现两种橙；② 「压力」在行动页是 `AppPalette.orange`、在趋势图是 `Color.orange`，色相接近但明度不同，跨页对照趋势时颜色对不上。

**改成什么**：建一张 `ChartPalette` 映射（约 12 行）：`readiness=AppPalette.green、stress=AppPalette.orange、hrv=AppPalette.pink(purple?)、rhr=AppPalette.sky、睡眠分期沿用 HypnogramChart.color（它已是唯一有收敛的图表色源）`。AppSectionHeader 调用点 tint 全部指到 AppPalette 侧。图表只换 foregroundStyle 实参，不动 Chart 结构。

**成本**：~25 行（映射 + 20 处调用替换）。
**影响面**：趋势页、洞察页、HRV/压力详情页。收益在深色模式与跨页对照时最明显。

---

### S4 · 空态四种形态并存：同一个「没数据」长四个样

**位置**：
- `TrendsView.swift:62` `ContentUnavailableView`（页级，大图标+两行文案）
- `TrendsView.swift:582 emptyHint`（卡级，「暂无数据」15pt 灰字，minHeight 80——一屏最多出现 7 次）
- `ActionView.swift:646 emptyDayNotice`（appCard + 图标 + 一句话，14pt）
- `InsightsView.swift:568,418`（内联纯文字，footnote）
- `LuckinDrinkPicker:130 / MccafeDrinkPicker:139 / FoodLibraryView:412 / HealthProfileView:174` 又是 `ContentUnavailableView`

**为什么成立**：行动页切到无数据的一天，提示是一行 14pt 小字；趋势页同一件事是半屏大图标 + 引导文案；趋势页每张卡里又退化为一句灰字。信息密度偏好（该用户的已知倾向）下，「暂无数据」占 80pt 高 × 7 张卡是明显的密度浪费；而页级空态反而需要引导（P0-2 的教训）。三种形态没有各自的适用规则，是「顺手用哪个就哪个」。

**改成什么**：定两条规则 + 一个组件：
1. **页级空态**（整页无数据）→ 统一 `ContentUnavailableView`，保留现有 4 处；
2. **卡级空态**（页有数据、单卡缺）→ 新建 `CardEmptyHint`：图标 14pt + 一句话 caption，高度 44pt 封顶（现 emptyHint 80pt → 44pt，趋势页一屏省出 ~250pt），替换 `emptyHint` 与 `emptyDayNotice`；
3. 内联文字保留给「半句话就能说清」的场景（Insights 的两句保留）。

**成本**：新组件 ~20 行 + 替换 ~10 处调用，~50 行。
**影响面**：趋势页（视觉变化最大：7 张卡变矮）、行动页、洞察页。

---

### S5 · 状态语义色旁路：H3 刚统一的四档色，详情页和趋势页没跟着走

**位置**：`TrendDayDetailView.swift:36,44`（状态分 `.green`、压力分 `.orange`）、`TrendsView.swift:404-414 dayRow`（readiness `.green`、stress `level.tint`——同一行两种来源）、`ActionView.swift:864`（「已跳过：…」`.orange` 系统橙）

**为什么成立**：首页 H3 状态色卡已经把「状态/压力」收敛到 `StressLevel.tint = AppPalette.green/lav/orange/pink` 这一套语义色上，且 `StressLevelStyle.swift` 明确注释它是「原型四档状态色」。但点进趋势日详情，状态分又变回系统 `.green`；趋势日列表里同一行 readiness 用系统绿、stress 用 AppPalette——同一行数据两种绿。用户刚验收过状态色卡，这套色是他的最新审美共识，旁路点等于在详情页把它打破。

**改成什么**：`TrendDayDetailView` 状态分用 `AppPalette.green`（或 readiness 专用 greenDeep）、压力分用 `StressEngine.level(...).tint`（与日列表同源）；`ActionView:864` `.orange` → `AppPalette.orangeText`（它是文字）。共 ~6 行。

**成本**：~6 行。**影响面**：趋势日详情、趋势日列表、行动页概览卡。最小的一条，可与 S2/S3 顺手一起做。

---

## UI 重构级（2 条）

### C1 · ChatView 是全 App 唯一的「渐变 + 发光 + 描边叠加阴影」页

**位置**：`ChatView.swift:111-119 emptyHints（橙→黄渐变圆 + 橙色 glow shadow）、:277-286 assistantAvatar（同款）、:182-189 userBubble（greenDeep→green 渐变底）、:239-252 assistantBubble（strokeBorder + shadow 同元素）、:360-378 发送按钮（渐变圆）`

**为什么成立**：全 App 的卡片语言是「平涂 + 极浅阴影」（AppCardModifier 注释：原型卡片无描边）；AppTheme 的 `ChartCallout` 注释自己写过「浮层用阴影表达层级，与描边二选一，不再叠加」。Chat 页一处都没有遵守：AI 头像是与产品无关的橙黄渐变发光球（健康 App 的品牌色系里没有橙黄渐变这回事）、用户气泡用了全 App 唯一的渐变底、assistant 气泡同时有描边+阴影+失败态变色。它不是「差」，是**换了一套视觉方言**——遮住 logo 能认出这是同一个 App 的每一页，唯独聊到一半认不出来。

**改成什么**：
1. AI 头像/空态：橙黄渐变 → `AppPalette.greenSoft` 圆底 + `AppPalette.greenDeep` sparkles，去 glow shadow；
2. 用户气泡：渐变 → 平涂 `AppPalette.greenDeep`，白字对比（估算 ≥4.5:1，实测确认）；
3. assistant 气泡：去 `strokeBorder`，保留 shadow（或反之，二选一）；失败态保留 `Color.red.opacity(0.06)` 底即可，去掉红描边。

**成本**：~30 行删改（净减代码）。
**影响面**：仅 Chat 页，无数据链路。建议与首页深浅截图并排确认。

---

### C2 · 「选一天」这个动作有两套周历组件：行动页与详情页长得不一样

**位置**：`ActionView.swift:551 dateSwitcher`（7 天 + 竖分隔线 + 日历图标 + 「回到今天」；选中 = greenSoft 底、圆角 14；今日 = greenDeep 字）vs `ActionCardSheets.swift:147 ActionDayStrip`（左右箭头翻周 + 7 天；选中 = tint.opacity(0.14) 底 + 1px 描边、圆角 10；无「回到今天」）

**为什么成立**：两者承担完全相同的任务（在某周内选一天），出现在同一条导航链上：行动页 `dateSwitcher` → 点饮食卡 → `DietDetailHost` 顶部 `ActionDayStrip`。用户刚在上一屏学会的控件（点格选日、右上有日历跳任意日），下一屏变成了另一个控件（箭头翻周、格子带描边）。选中态表达（填充 vs 填充+描边）、今日标记（绿字 vs 绿字+同样式）、圆角（14 vs 10，都不在刻度上）三处不一致。且 ActionDayStrip 用描边表达选中，又违反「阴影与描边二选一」的全 App 约定。

**改成什么**：以 `dateSwitcher` 的视觉为准抽一个 `WeekDayStrip` 组件（参数：`selectedDate` binding、`showsDatePicker`、`tint`）：
- 选中 = tint.opacity(0.14) 填充 + 圆角 12（去掉描边）；
- 今日 = tint 色字（不带填充）；圆角统一 R12；
- 详情页宿主（DietDetailHost/FitnessDetailHost）换用同一组件，箭头翻周保留为可选参数。

**成本**：合并两组件 ~60 行（net 大约持平，dateSwitcher 逻辑迁入）。
**影响面**：行动页顶部、饮食/健身详情页顶部。交互行为（点格选日）不变，只归一外观与圆角。

---

## 排版级（3 条）

### T1 · 圆角刻度失守：AppTheme 明令三档，实测 12 种值、27 处离档 【建议先做 #3】

**位置**（离档的代表点）：`ActionView.swift:577` 周历格 14、`ActionView.swift:1223` ActionVitalsCard 18、`ActionCheckInSheet.swift:479` recordsButton 30、`TrendsView.swift:126` dateRangeBar 16、`TrendsView.swift:163` promoBanner 18、`ActionCardSheets.swift:203` ActionDayStrip 10、`ChatView.swift` 14/18/20 混用、`FoodRecognitionView.swift` 9/10/14 多处、`TrendDayDetailView`、`InsightsView.swift:748` 16

**为什么成立**：`AppTheme.swift:262` 注释原文「R8/R12/R20 三档按角色取用，**禁止再出现 9/10/14/16/24 等孤立值**」——这条规范是 B5 轮用户批准过的，但规范写完后没做替换，全库仍留着 12 种值。30（recordsButton）和 28 是「想写 Capsule 又写了大圆角矩形」的中间态；10 和 14 多出现在周历类小控件（应 R8 或 R12）。

**改成什么**：机械映射——9→8、10→8（小控件）/12（按钮）、14→12、16→12（内联）/20（卡片）、18→20、28/30→`Capsule()` 或 20。逐条用角色判定：内容卡片 → 20；按钮/胶囊/内联卡 → 12；日历格/小数值框 → 8。

**成本**：~35 行纯数值替换，零逻辑风险。
**影响面**：全 App。默认观感变化细微（14→12、18→20 各差 2pt），属「对齐严谨度」收益，符合该用户对刻度的偏好。

---

### T2 · 同屏两套卡片标题字号：行动页五张主卡 13pt，旁边卡片 17pt

**位置**：`ActionView.swift:1169-1171`（ActionVitalsCard title = `AppType.small` 13pt semibold）vs 同屏 `overviewCard:800`、`suggestionCard:699`、`moodCard:765`（`.headline` 17pt）；切到洞察 tab 后所有卡头又是 `AppSectionHeader` = `.headline` 17pt（`ActionHubView` 两个 tab 共用一屏宽）

**为什么成立**：ActionVitalsCard 的标题是「睡眠/健身/饮食/饮水/咖啡因」——五张可点进详情的主卡，标题却是全卡最小级的 13pt（与 11pt 的指标 label 只差 2pt）；同一屏的「今日概览/智能建议/感受记录」都是 17pt。切到洞察 tab，卡片标题整体变回 17pt。同一容器、同一任务层级（都是「卡片标题」），字号差 4pt 且随 tab 切换跳变，层级信号互相打架。

**改成什么**：ActionVitalsCard 标题升到 `AppType.callout`（16pt）或 `.headline`（17pt），指标 label 保持 11pt 不动（层级差拉开到 5–6pt）；若原型就是 13pt 密度，则反向把 overview/suggestion/mood 的标题降到同档——**二选一，不允许中间态**。此项涉及原型还原判断，建议确认原型稿后执行。

**成本**：~5 行（改一处 font token）。**影响面**：行动页五张卡 + 顶部三卡。需真机确认五张卡标题升档后行高不撑破 15pt 垂直内边距。

---

### T3 · 「已跳过/提示性彩色文字」字号与色彩档不配：11pt 上彩色，旁边 11pt 用灰

**位置**：`ActionView.swift:861-865`（「已跳过：心率、血氧」`.caption2` 11pt + `.orange`）、`InsightsView.swift:543-549`（「影响 大/中/小」胶囊已按 P1-10 修过，用 `.primary` 文字 + tint 底——正确样板）、`IntakeRecordListView.swift:74`（notice `.orange` 文字）、`OnboardingView.swift:116`（授权被拒提示 `.orange` 15pt）

**为什么成立**：InsightsView 的胶囊已经是正确做法（彩色底 + 主色文字），但同类「警示一句话」在行动页/记录页/引导页仍是彩色直接当文字，且都在 11–15pt 的小字号上。四处在语义上都是「warning」，表达方式却不统一（橙字 / 橙字+无底 / 胶囊）。这是 P1-10 修复的最后一块：警示类正文。

**改成什么**：统一为「`AppPalette.orangeText` 文字 + 不加底」用于行内警示（3 处替换）；需要强调的（如打卡上限提示）用 `orangeSoft` 胶囊底 + `orangeText` 文字（对齐 InsightsView 样板）。

**成本**：~10 行。**影响面**：行动页、当日记录页、引导页。与 S2/S5 同批执行。

---

## 建议先做的 3 条

| # | 条目 | 理由 |
|---|---|---|
| 1 | **S2 对比度回潮** | token 已经存在，只差接线；病灶在用户每天必看的五张主卡上，且 11pt 小字 × 1.7:1 是全 App 最差的一处。~25 行，收益立现，深浅模式各截一张即可验收。 |
| 2 | **S1 身份色归一** | 与 S2 同文件同批次（先在 AppPalette 补 water/sleep/coffee + waterDeep/coffeeText，再统一替换）。做完之后「水/睡眠/咖啡因」三个核心概念的颜色第一次真正跨页稳定——这是「颜色干活」的地基，也是 S3/S5 的前置。 |
| 3 | **T1 圆角刻度** | 纯数值替换、零逻辑风险，35 行一次性把 B5 批准的规范真正落地；此后新代码有明确的唯一参照，不会回潮。 |

三条合计 ~100 行、全部不动布局与数据链路，可在一批完成；完成后跑 TYPE_SCALE §6.1 脚本 + 深浅双模式截图对比验收。C2（周历归一）作为下一批的第一个结构性改动。
