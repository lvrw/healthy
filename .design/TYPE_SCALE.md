# Healthy 字号收敛 → Dynamic Type 落地规则

> **规范文档，未改任何业务代码**（唯一写入的是本文件）。前端照此执行，每条都给 `文件:行`。
> 依据：`.design/AUDIT_REPORT.md` P1-9「全局 Dynamic Type 失效」。
> 部署目标 iOS 18，真机 iPhone 15 Pro Max。
>
> ⚠️ **本文件编写期间前端已在并行施工**，行号与计数每几十分钟就变一次。
> **①  以「符号名 + 字号」定位为准，行号仅作首次索引。**
> **②  验收一律以 §6.1 脚本输出的实时数字为准，不要用本文件里的快照数当 KPI。**
> §0 的数字是某一时刻的快照，用来让你判断「还剩多少量级」，不是验收标准。

---

## 0. 状态看板（快照，非验收标准）

基线 `grep -rn "\.system(size:"` **140 处**。并行施工中：140 → 58 → 61（改一处行号会漂，数字有 ±3 噪声）。

| 阶段 | 章节 | 状态 |
|---|---|---|
| `AppType` 补 4 个语义档 + `rounded()`、清理 7 个 0 引用定量档 | §1.C | ✅ **已落地**（防重复添加） |
| A 表：精确命中语义档（11/12/13/15/16/17/20/22/28/34） | §1.A | ✅ 文字类已清零 |
| B 表：±1pt 对齐（9/10/14/18/19/22/23/24） | §1.B | ✅ 已落地 |
| 7 处 `AppType.display(N)` | §1.D | ✅ 已全部替换 |
| `@ScaledMetric` 非档位大数字 | §二 | ✅ 16 条已全部声明 |
| 裁切风险 R1–R11 | §四 | ✅ **11 条全部闭环** |
| 封顶范围 / 层级倒挂 | §四 **R12（新增）** | ⚠️ **档位作废，见 §七** |
| 环被拉成椭圆（`minWidth` 无上限） | §八 **R14（真机验收后新增，P0）** | 🔴 **3 处待修 ← 最高优先级，先于 R13** |
| 封顶档位修正（`accessibility1` → `xxxLarge`）+ 环径不缩放 | §七 **R13（真机验收后新增）** | 🔴 **6+4+2 处待改** |
| 图标 E1 行内（42 处） | §1.E | ✅ 37 处已改，**剩 4 处收尾**（`FoodLibraryView:63` 属 X3 豁免，不算） |
| 图标 E2/E3 + X\* 豁免（40 处） | §三 | ⬜ **不要动** |

### 0.1 140 处的真实构成（别按字号列表 sed）

| 类别 | 数量 | 处理 |
|---|---:|---|
| `Image(systemName:)` + `.system(size:)` —— **图标** | 70 | 三档：42 行内改 / 20 固定底座 / 8 插图 |
| `Text` / `TextField` / emoji —— **文字与数值** | 60 | 已按 A/B 表清完，余下全是 `@ScaledMetric` 大数字 |
| `AppTheme.swift` 自身 | 1 | `display(_:)` 实现，保留 |
| 注释 | 1 | — |

另有 **7 处 `AppType.display(N)`**（同属写死字号但绕过 grep）→ **✅ 已全部替换**。

### 0.2 决策依据：iOS 默认语义字号（`.large` 档）

| TextStyle | 默认 pt | TextStyle | 默认 pt |
|---|---:|---|---:|
| `.largeTitle` | 34 | `.body` | 17 |
| `.title` | 28 | `.callout` | 16 |
| `.title2` | 22 | `.subheadline` | 15 |
| `.title3` | 20 | `.footnote` | 13 |
| `.headline` | 17（**自带 semibold**） | `.caption` | 12 |
|  |  | `.caption2` | 11 |

映射表就建在这张表上。**默认字号不变 = 落到同 pt 的语义档**，这是硬约束，不是偏好。

### 0.3 现状三个坑（改之前必须知道）

1. **`AppType.body` 是 15pt（`.subheadline`），不是 SwiftUI 的 `.body`（17pt）。**
   想把 17pt 换掉时**绝对不能用 `AppType.body`** —— 正好就是「13 变 15」那类事故。17pt 用 `AppType.paragraph`。
2. **`AppType.size10…size24` 七个定量档引用数为 0**，已随本轮清理删除（若在旧分支上看到，直接删）。
3. **7 个原有语义档在改造前全库只被引用 4 次。** 所以这不是「补几个 token」，是**把上百个散点接到一套几乎没人用的 token 上** —— 这也是为什么必须一次性收敛，分次做必然回潮。

---

## 一、映射表

### A. 精确命中语义档（0pt 偏差，默认外观完全不变）✅ 已落地

| 原字号 | 目标 | 说明 |
|---:|---|---|
| 11 | `AppType.tiny`（`.caption2`） | 周历星期字、卡片角标、链接副标 |
| 12 | `AppType.caption`（`.caption`） | 日期副行、说明小字 |
| 13 | `AppType.small`（`.footnote`） | 最大宗：卡片标题副行、行内标签、胶囊文案 |
| 15 | `AppType.body`（`.subheadline`） | 列表主文字、行内可点文字 |
| 16 | `AppType.callout`（`.callout`） | 圆形按钮图标、行内标题 |
| 17 | 原 `weight ≥ .semibold` → `AppType.cardTitle`（`.headline`）<br>原 `regular / medium` → `AppType.paragraph`（`.body`） | **必须按原 weight 分流**，否则 semibold 被抹平 |
| 20 | `AppType.sectionTitle`（`.title3`） | 时间大字、页内小节标题 |
| 22 | `AppType.metricValue`（`.title2`） | 指标值、单位旁大字 |
| 28 | `AppType.pageTitle`（`.title`） | 页面大标题 |
| 34 | `AppType.rounded(.largeTitle)` | 评分 / 心率 / 质量分主数值 |

**为什么 17pt 要分两支**：`.headline` 自带 `.semibold`，套到原 17pt regular 上会无端加粗；`.body` 是 17pt regular，正好补齐。这是全表唯一需要看原 weight 的位置。

### B. ±1pt 档位对齐（可接受，视觉不可辨）✅ 已落地

| 原字号 | 目标 | 偏差 | 说明 |
|---:|---|---:|---|
| 9、10 | `AppType.tiny`（`.caption2`） | +1~+2 | 胶囊副行「480 mg」、图表星期字、`选产品`。<br>审计已判默认态偏小；全在可增长容器（胶囊 / 图表列 / 行内）内，不撑破 |
| 14 | `AppType.body`（`.subheadline`） | +1 | 周历日期数字、行标题 |
| 18 | `AppType.sectionTitle`（`.title3`） | +2 | 仅图标（见 E 表），无基线依赖 |
| 19、20 | `AppType.sectionTitle`（`.title3`） | 0~+2 | 仅图标 |
| 22、23、24 | `AppType.metricValue`（`.title2`） | -2~0 | 仅图标（`plus` / `xmark` / `photo` / FAB）。图标无基线依赖，±2 可接受 |
| 26、30、32 | **不进档位** → `@ScaledMetric` | — | 22 与 28 之间是空档，硬塞会改 2–6pt。见 §二 |

**唯一拒绝进表的：26 / 30 / 32 / 36 / 38 / 50 / 52 / 64 / 72。** 它们落在 `title2(22) → title(28) → largeTitle(34)` 的空隙里，最近档位也是 2–28pt 偏差。对主数值而言那不是对齐，是改设计。→ 一律 `@ScaledMetric` 保真缩放。

### C. 变体表达：weight / `design: .rounded` 怎么落地 ✅ 已落地

**先澄清一个 API 事实**（写错了前端会白干）：

> **SwiftUI 没有 `Font.system(size:relativeTo:)`。**
> `relativeTo` 只存在于 `Font.custom(_:size:relativeTo:)`；`Font.system(size:weight:design:)` 是纯固定 pt。
> 所以「保留原字号 + 跟随 Dynamic Type」= `@ScaledMetric` 包住 size 再传给 `.system(size:)` ——
> 这也正是 `AppTheme.swift` 注释已写明的约定，本规则沿用。

三条组合路径，按优先级：

| 场景 | 写法 | 新增 API |
|---|---|---|
| 语义档 + weight | `.font(AppType.small.weight(.semibold))` | 否（`Font.weight(_:)` 保留缩放） |
| 语义档 + `.rounded` | `.font(AppType.rounded(.title2, weight: .bold))` | 1 个组合器 |
| 非档位字号 + weight + `.rounded` | `@ScaledMetric` + `.system(size:weight:design:)` | 否（就地写） |

**为什么不「给每个 weight 补一个 token」**：7 档 × 3 weight × 2 design = 42 个 token，必爆且没人记得住。1 个组合器覆盖全部笛卡尔积。

**已落地到 `AppTheme.swift` 的 API（勿重复添加，会 duplicate declaration）**：

```swift
static let caption      = Font.caption      // 12
static let callout      = Font.callout      // 16
static let sectionTitle = Font.title3       // 20
static let paragraph    = Font.body         // 17，不是 AppType.body（15）
static func rounded(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
    .system(style, design: .rounded).weight(weight)
}
```

### D. 7 处 `AppType.display(N)`（grep 抓不到）✅ 已全部替换

| 位置 | N | 目标 | 状态 |
|---|---:|---|---|
| `StressInsightsCard.swift:338` | 20 | `AppType.rounded(.title3)` | ✅ |
| `AutonomicSummaryCard.swift:47` | 22 | `AppType.rounded(.title2)` | ✅ |
| `StatusBannerView.swift:80` | 34 | `AppType.rounded(.largeTitle)` | ✅ |
| `StressReadingViews.swift:43` | 34 | `AppType.rounded(.largeTitle)` | ✅ |
| `StatusBannerView` | 32 | `@ScaledMetric @.title`，基准 32 | ✅ |
| `TodayView` | 30 | `@ScaledMetric @.title`，基准 30 | ✅ |
| `CurrentStateCard` | 26 | `@ScaledMetric @.title2`，基准 26 | ✅ |

### E. 图标 70 处：分三档，只有 41 处要改（已改 37，剩 4）

| 档 | 判定 | 数量 | 处理 | 理由 |
|---|---|---:|---|---|
| **E1 行内图标** | 与文字同行、承担语义（`chevron` / `trash` / `plus` / `sparkles`），后面无 `frame(width:)` | 42（其中 1 处属 X3 豁免） | **改语义字体**：`.font(AppType.tiny.weight(.semibold))` 等，尺寸按 A/B 表 | 与文字同缩放，否则「字变大了箭头还小」 |
| **E2 固定底座图标** | 图标后 1–2 行有 `.frame(width: N, height: N)`（32/38/40/60 底座） | 20 | **保持固定 pt，登记豁免** | 底座是触控目标（固定尺寸），放大只会在框内溢出，触控面积不变 |
| **E3 插图图标** | `size ≥ 30`（空态 / 引导页 / 卡面底纹） | 8 | **保持固定 pt，登记豁免** | 图形不是文字。放大后会把引导文案挤到首屏外 |

E2 的 20 处：`RootView:337`、`InsightsView:531`、`ChatView:112/279/364`、`CurrentStateCard:20`、`MealTimelineCard:172`、`TodayView:429`、`BodyAgeDetailView:191`、`ActionView:576`、`ActionCheckInSheet:305/856`、`FitnessRingDetailView:150`、`ActionCardSheets:219`、`FoodRecognitionView:1007/1089/1301/1407/1414`、`FoodLibraryView:115`。

E3 的 8 处：`TodayView:252/1012`(30)、`TrendsView:145`(30)、`FoodRecognitionView:879`(36)、`FoodLibraryView:110`(52)、`OnboardingView:51`(64)、`:74/:117`(56)。

> **E1 不用 `.imageScale()` 的理由**：`.imageScale` 只调相对比例，不能锁定当前视觉大小，会破坏「默认字号不变」这条硬约束。用语义字体 + weight 才是 0pt 偏差。

**E1 剩余 4 处（收尾清单，按 A/B 表映射）**：

| 位置 | 原值 | 目标 |
|---|---|---|
| `RootView.swift:254` FAB `plus` | 23 `.bold` | `AppType.metricValue.weight(.bold)`（22，-1） |
| `ActionView.swift:1069` | 18 `.semibold` | `AppType.sectionTitle.weight(.semibold)`（20，+2） |
| `ActionView.swift:1092` | 18 `.semibold` | 同上 |
| `TodayView.swift:239` | 14 `.semibold` | `AppType.body.weight(.semibold)`（15，+1） |

> `FoodLibraryView:63`（`size * 0.5`）虽是裸值但属 **X3 缩略图占位符**，登记豁免，不要动。

### F. 变体写法（三元表达式，2 处特例）

| 位置 | 原写法 | 处理 |
|---|---|---|
| `ActionCheckInSheet` 饮品按钮标题 | `size: isWater ? 16 : 14` | 拆成 `isWater ? AppType.callout : AppType.body` —— **两个档位都精确，不需要 @ScaledMetric** |
| `ActionHubView` tab 选中态 | `size: isActive ? 27 : 24` | 双 `@ScaledMetric` 基准 27/24，均 `@.title` ✅ 已落地 |

---

## 二、`@ScaledMetric` 逐条清单（16 条声明，全部是真实内容）

**规则**：
- 基准值 = 当前写死的 pt，**一个字都不改** —— 默认字号下像素级不变；
- `relativeTo` 取**不大于基准的最接近语义档**；≥36 一律 `.largeTitle`（DT 曲线在大字号区最平缓，72pt 不至于被放到 140pt 撑爆 390pt 屏）；
- **≥50pt 的位置，父容器必须加 `.dynamicTypeSize(...DynamicTypeSize.accessibility1)` 封顶**（见 §四 R1/R4/R5）。

### 已完成（16 条 / 16 个声明）

| # | 位置（符号定位） | 基准 | relativeTo |
|---:|---|---:|---|
| 1 | `FoodRecognitionView` 单餐评分大数值 `scoreHeroSize` | 72 | `.largeTitle` |
| 2 | `ActionCheckInSheet` 饮水量 `amountValueSize` | 64 | `.largeTitle` |
| 3 | `ActionCheckInSheet` 手输水量 `volumeFieldSize` | 50 | `.largeTitle` |
| 4 | `BodyAgeDetailView` 身体年龄 `ageValueSize` | 50 | `.largeTitle` |
| 5 | `FoodRecognitionView` 日评分卡 `dayScoreSize` | 38 | `.largeTitle` |
| 6 | `FoodRecognitionView` 本餐评分小卡 `mealScoreSize` | 30 | `.title` |
| 7 | `StatusBannerView:21` `stateWordSize` | 32 | `.title` |
| 8 | `TodayView:26` `trendMetricSize` | 30 | `.title` |
| 9 | `CurrentStateCard:13` `metricValueSize` | 26 | `.title2` |
| 10 | `ActionView:22` `stateRingSize` | 26 | `.title2` |
| 11 | `MetricRing:12` `valueSize` | 26 | `.title2` |
| 12 | `FitnessRingDetailView:13` `ringValueSize` | 32 | `.title` |
| 13 | `TrendDayDetailView:8` `readinessScoreSize` | 36 | `.largeTitle` |
| 14 | `TrendDayDetailView:9` `stressScoreSize` | 36 | `.largeTitle` |
| 15/16 | `ActionHubView:21/22` `activeTabSize` / `idleTabSize` | 27 / 24 | `.title` |

> **1–4 是必须封顶的四项**（≥50pt），见 §四 R1/R4/R5 —— 声明加了但容器没放开，等于没修。

### 存量合规、不要动（8 条 / 9 个调用点）

| 文件 | 已声明 |
|---|---|
| `HealthProfileView:29-30` | `bodyAgeValueSize=40 @.largeTitle`、`metricValueSize=30 @.title2`（调用 `:243/:387/:395/:452`） |
| `ShareCardView:20-22` | `statusWordSize=64`、`sleepTitleSize=44`、`statValueSize=30`（调用 `:133/:157/:189`） |
| `MoodRecordSheet:17-19` | `currentEmojiSize=34`、`selected=24`、`moodEmojiSize=20`（调用 `:47/:93`） |

`ShareCardView` 特别说明：分享图是**固定画布 400×525 / 320×420**，但 3 处文字都带 `minimumScaleFactor(0.7)` + `lineLimit(1)`，缩放有兜底，**保持现状**，不回退成固定字号。

---

## 三、必须保持固定、登记豁免（40 处）

| 组 | 位置 | 数量 | 理由 |
|---|---|---:|---|
| **X1 固定底座图标** | §1.E2 的 20 处 | 20 | 底座是固定触控目标（32/38/40/60），图标放大只在框内溢出，触控面积不变 |
| **X2 插图图标** | §1.E3 的 8 处 | 8 | 空态 / 引导页 / 卡面底纹。图形不是文字；放大后把引导文案和「授权」按钮推出首屏 |
| **X3 缩略图占位符** | `FoodLibraryView:63`（`size * 0.5`） | 1 | 尺寸由容器 `frame(width:height: size)` 驱动，跟随 DT 会与图片裁切框错位 |
| **X4 图表坐标轴文字** | `RestingHRIntradayChart:127`(9) | 1 | 轴标签空间由图表高度固定分配，放大必与相邻刻度重叠。Apple Charts 自身也锁轴标签 |
| **X5 存量 `@ScaledMetric`** | §二「存量合规」9 个调用点 | 10 | — |

**豁免的硬条件（写进 CI 注释）**：必须满足其一 —— ① 在 `frame(width:height:)` 内；② 是 `Image` 插图；③ 是图表坐标轴。
**`Text` 永远不许进豁免。** 否则「豁免」会变成偷懒通道。

---

## 四、裁切风险（11 条已闭环 + R12 新增）

判定方法：文字会放大 + 容器尺寸固定 = 必裁。以下每条都核过容器。

### 4.1 原始登记（8 条，均已于本轮闭环 —— 症状描述留档备查，改动点见 4.2）

| # | 位置 | 症状 | 建议处理 |
|---:|---|---|---|
| **R1** | `ScoreRing.swift:47` `.frame(width:132, height:132)` + `:38` 34pt | 34→AX 约 1.5 倍，三位数「100」+ `caption` 在 132pt 圆内必溢出（`BriefingDetailSheet:129-130` 还是两环并排） | `.frame(minWidth:132, minHeight:132)`；数字 `.lineLimit(1).minimumScaleFactor(0.8)`；或外层 `.dynamicTypeSize(...accessibility1)` |
| **R2** | `MetricRing.swift:42` `.frame(width:108, height:108)` + 26pt | 同上，且 108 更小 | 同 R1，`minimumScaleFactor(0.75)` |
| **R3** | `ActionView.swift:813` `.frame(width:88, height:88)` + 26pt | 最紧的一个，88pt 圆装 26pt 数字 | 同 R1；建议环尺寸也 `@ScaledMetric` |
| **R4** | `BodyAgeDetailView.swift:35/46` 212/236 圆 + `:53` 50pt | 50pt 放大 1.5 倍 ≈ 75pt，直接压到圆环线上 | 圆环尺寸 `@ScaledMetric(relativeTo:.largeTitle)` 同步放大 + `.dynamicTypeSize(...accessibility1)` |
| **R5** | `ActionCheckInSheet.swift:740` `TextField.frame(width:130)` + `:738` 50pt | 「1200」×50pt 已接近 130pt，放大必截断，且是输入框 | `width` 改 `minWidth:130`，配 `@ScaledMetric` 基准 130；或 `.fixedSize()` 并让 HStack 允许换行 |
| **R8** | `TodayView.swift:362` `noteText` `.lineLimit(1)` + 同行 `:359` 图标 | `trendMetric` 三列布局，图标已从 8pt 升到 11pt，文字放大后整行被裁成省略号（**这条因图标改造而恶化**） | `lineLimit(2)` 或去 `lineLimit`；或整卡 `.dynamicTypeSize(...accessibility1)` |
| **R10** | `FoodRecognitionView.swift:1993-2006` 72pt + `/ 100` + 胶囊同行 | 72 放大后 `Spacer` 被压到 0，右侧胶囊被推出屏 | 数字 `.lineLimit(1).minimumScaleFactor(0.6)`；或 HStack 改 `ViewThatFits` 降级为上下两行 |
| **R11** | `OnboardingView.swift:74-90` 56pt 图标 + HealthKit 长文案 + 底部按钮 | 全 App 最长的一段文案（近 200 字），放大后按钮被挤出可视区 | 每屏包 `ScrollView`，按钮移出滚动区固定在底部安全区 |

### 4.2 已闭环（11 条，供回归时核对，别改回去）

| # | 位置 | 已做 |
|---:|---|---|
| R1 | `ScoreRing.swift:51-53` | `frame(minWidth:132, minHeight:132)` + `.minimumScaleFactor(0.8)` + AX1 封顶 |
| R2 | `MetricRing.swift:48-50` | 同 R1，108pt + `.minimumScaleFactor(0.75)` |
| R3 | `ActionView.swift:819-821` | 同 R1，88pt |
| R4 | `BodyAgeDetailView.swift:11-13,67-69` | 环径 212/236 已 `@ScaledMetric` + `frame(minHeight:250)` + AX1 封顶 |
| R5 | `ActionCheckInSheet.swift` | `frame(width:130)` → `minWidth: volumeFieldWidth`（已 `@ScaledMetric`） |
| R6 | `ActionView.swift:1191` | 固定 `width: 96/86` → **`minWidth`** |
| R7 | `ActionView.swift:546-552` 周历 7 列 | 语义档 + `.lineLimit(1).minimumScaleFactor(0.7)` |
| R8 | `TodayView.swift:368` | `noteText` `lineLimit(1)` → **`lineLimit(2)`** |
| R9 | `ActionHubView:21-22` | 双 `@ScaledMetric`（27/24）。<br>**仍建议**（非阻塞）：改为字重+色深表达选中，或外层 `ScrollView(.horizontal)` |
| R10 | `FoodRecognitionView.swift:2004-2005,2019` | `.lineLimit(1).minimumScaleFactor(0.6)` + AX1 封顶 |
| R11 | `OnboardingView.swift` | 引导页已包 `ScrollView`（2 处） |

⚠️ **R1–R5、R10 的封顶范围有缺陷，见 R12** —— 闭环不等于做对，这 5 处还要再动一次。

**优先级**：R1–R5 > R10 > R8/R11。R1–R5 都是「数字被裁掉」= 信息丢失；其余是可读性下降。

### 4.3 R12（新增，复检时发现）· 封顶只套在数值上 → 大字号下层级倒挂

R1–R5 的封顶都加在**数值环/数值行**这一层，但同屏的说明文字在**封顶范围外**，会一路放大到 AX5。
结果：主数值停在 AX1，说明文字继续涨到 AX5，**两者的字号差被压平甚至反转**，视觉层级从「大数字 + 小注释」变成「小数字 + 大注释」。代码 review 看不出来（单看每处都对），只有把两者放一起比字号才暴露。

| 位置 | 封顶范围 | 逃逸在外的文字 |
|---|---|---|
| `ScoreRing.swift:53` | 只套 132 圆 | `:57` `Text(caption)`（`.caption`） |
| `MetricRing.swift:50` | 只套 108 圆 | `:51` `Text(caption)`（`.caption2`） |
| `ActionView.swift:821` | 只套 88 圆 | `overviewHeadline`（`.subheadline`） |
| `BodyAgeDetailView.swift:69` | 只套 hero ZStack | `:72` `Text("实际年龄 …")`（`.caption`） |
| `FoodRecognitionView.swift:2019` | 只套评分行 | `:2024` `Text(note)`（`.caption`） |

**改法（每处一行）**：把 `.dynamicTypeSize(...accessibility1)` 从数值容器**上移到整卡 / 整节的外层容器**，让同一视觉组内的主值和说明一起封顶。

**判据（不猜倍数，直接算）**：跑下面这段，比较两个字号；**主值必须严格大于说明字**。

```swift
func testNoHierarchyInversion() {
    let ax1 = UITraitCollection(preferredContentSizeCategory: .accessibilityLarge)
    let ax5 = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
    // 主值停在 AX1、说明字涨到 AX5 —— 这个组合就是 R12 的出错条件
    let value = UIFontMetrics(forTextStyle: .largeTitle)
        .scaledFont(for: .systemFont(ofSize: 34), compatibleWith: ax1).pointSize
    let note  = UIFontMetrics(forTextStyle: .caption)
        .scaledFont(for: .systemFont(ofSize: 12), compatibleWith: ax5).pointSize
    XCTAssertGreaterThan(value, note, "AX5 下说明字压过主数值 = R12 未修")
}
```

**通过线**：五处对应组合全部 `value > note`。不通过的，就把封顶上移到整卡。
不改的代价：对最依赖辅助字号的那批用户，卡片读起来是「小标题 + 大注释」，信息结构反了。

> **注**：`ActionCheckInSheet` 的两处封顶（`:378` 套「数值+单位」整块、`:786` 套整张输入卡）**范围正确，不在 R12 内** —— 整个视觉块一起封顶，没有逃逸文字。

> 附带发现（不属本规则范围，仅提示）：`ActionHubView` 的 `Text("✦")`（U+2726）落在 `[\x{2700}-\x{27BF}]` 区间，会被 emoji 门禁判为「emoji 作功能图标」。建议换 SF Symbol 或纯色分隔块。

---

## 五、落地步骤

**顺序错了会返工**：

0. ~~`AppTheme` 补 4 个语义档 + `rounded()`、删 7 个死 token~~ ✅ 已完成。
1. ~~A 表 45 处~~ → 构建 + 截图确认默认字号零变化 ✅ 已完成。
2. ~~B 表（9/10/14/18/19/22/23/24）~~ ✅ 已完成。
3. ~~§二 16 条 `@ScaledMetric` 声明~~ ✅ 已全部落地。
4. ~~§四 R1–R5、R8、R10、R11 壳层处理~~ ✅ 已全部闭环。
5. **§四 R12：把 5 处 `.dynamicTypeSize` 封顶从数值容器上移到整卡** —— **这是唯一未闭环项**，每处一行。
6. **E1 剩余 4 处行内图标**收尾（清单见 §1.E）。
7. **E2/E3/X\* 一动都不动。**

### 示例 1 · 普通 Text（A 表）

```swift
// Before
Text("\(Int(value)) ml").font(.system(size: 13, weight: .semibold))
// After   — .footnote = 13pt，默认字号零变化
Text("\(Int(value)) ml").font(AppType.small.weight(.semibold))
```

### 示例 2 · 带 weight + `.rounded` 的数值（A 表 / D 表）

```swift
// Before — ScoreRing
Text(value.map { "\(Int($0.rounded()))" } ?? "—")
    .font(.system(size: 34, weight: .bold, design: .rounded))
    .monospacedDigit()
// After — 34pt 正好是 .largeTitle，不需要 @ScaledMetric
Text(value.map { "\(Int($0.rounded()))" } ?? "—")
    .font(AppType.rounded(.largeTitle))     // 保留 .rounded + .bold + Dynamic Type
    .monospacedDigit()
    .lineLimit(1)
    .minimumScaleFactor(0.8)                // R1 兜底
```

### 示例 3 · `@ScaledMetric` 大数字（非档位字号）

```swift
// Before — FoodRecognitionView 单餐评分
Text("\(Int(evaluation.score.rounded()))")
    .font(.system(size: 72, weight: .bold, design: .rounded))
    .monospacedDigit()

// After
@ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 72

Text("\(Int(evaluation.score.rounded()))")
    .font(.system(size: scoreSize, weight: .bold, design: .rounded))
    .monospacedDigit()
    .lineLimit(1)
    .minimumScaleFactor(0.6)

// 父容器（R10）：72 × AX 上限 ≈ 112pt，390pt 屏装不下无限放大
.dynamicTypeSize(...DynamicTypeSize.accessibility1)
```

### 示例 4 · 三元变体（F 表）

```swift
// Before
.font(.system(size: isWater ? 16 : 14, weight: .semibold))
// After — 两个档位都精确命中，零 @ScaledMetric
.font(isWater ? AppType.callout.weight(.semibold) : AppType.body.weight(.semibold))
```

> `@ScaledMetric` 是 **View 的属性包装器**，不能写在 `AppType` 这类 enum 里。所以 `display(_:)` 永远不可能自己缩放 —— 这是它必须退场的根本原因。

---

## 六、自检方法（不跑 GUI 也能验）

### 6.1 静态断言：文字里不许再有裸字号

```bash
python3 - "$PWD" <<'EOF'
import re, sys, pathlib
root = sys.argv[1]
num, var = [], []
for p in pathlib.Path(root).rglob("*.swift"):
    if "/build" in str(p) or "/DerivedData" in str(p): continue
    lines = p.read_text(errors="ignore").split("\n")
    for i, l in enumerate(lines):
        if ".system(size:" not in l or l.strip().startswith("//"): continue
        if "static let" in l or "func " in l: continue
        if re.search(r"Image\(\s*(systemName|uiImage)", "\n".join(lines[max(0,i-1):i+1])): continue
        if "size: size," in l or "size: size)" in l: continue        # AppType.display 实现
        (num if re.search(r"size:\s*\d", l) else var).append(f"{p.name}:{i+1}  {l.strip()[:56]}")
print(f"数值裸值 {len(num)} 处（目标 0）："); [print("  ",x) for x in num]
print(f"变量尺寸 {len(var)} 处（应全是 @ScaledMetric 调用）："); [print("  ",x) for x in var]
EOF
```

**通过线**：`数值裸值 0 处` —— **唯二合法例外是 X4 图表坐标轴**（`RestingHRIntradayChart`、`HRVView` 各 1 处，§三已登记豁免）。
除这两处外只要再冒出 1 处，就是漏网，不许放过。

`变量尺寸` 里的每一行必须能被 §二 的某个 `@ScaledMetric` 声明解释上 —— 出现一个解释不上的变量，说明有人在 View 里手搓了 `let size: CGFloat`，同样违规。

**复核图标豁免**：把 `Image` 判断去掉重跑，剩余应为 **28**（E2 的 20 + E3 的 8）。

### 6.2 默认字号不变：单测断言（比截图可靠）

```swift
func testSemanticTokenPremisesHold() {
    // 映射表的成立前提：默认档位 pt 未被系统改动
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .caption2).pointSize, 11)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .caption).pointSize, 12)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .footnote).pointSize, 13)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .subheadline).pointSize, 15)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .callout).pointSize, 16)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .body).pointSize, 17)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .headline).pointSize, 17)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .title3).pointSize, 20)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .title2).pointSize, 22)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .title).pointSize, 28)
    XCTAssertEqual(UIFont.preferredFont(forTextStyle: .largeTitle).pointSize, 34)
}
```

**通过线**：全绿。任何一条红 = 映射前提被推翻，**先改表再改码**。
**人眼验证**：A/B 表那批提交，真机默认字号下截图与改动前逐像素对比 —— 只允许图标 weight 有 0pt 差异，**文字位置必须完全一致**。

### 6.3 大字号不裁切：三张定点预览

无需启动 App，Preview 里把 `\.dynamicTypeSize` 打到最大：

```swift
#Preview("AX5 · ScoreRing") {
    ScoreRing(title: "身体状态", value: 100, tint: .green, caption: "优秀")
        .environment(\.dynamicTypeSize, .accessibility5).padding()
}
#Preview("AX5 · 饮水金额区") { ActionCheckInSheet(/* 现有最简入参 */)
        .environment(\.dynamicTypeSize, .accessibility5) }
#Preview("AX5 · 指标卡两列") { /* ActionView metrics 行 */
        .environment(\.dynamicTypeSize, .accessibility5) }
```

**通过线（三条全过）**：
1. **`.large`**：与改动前截图位置一致（§6.2 人眼验证）。
2. **`.accessibility1`**：R1–R5 的五个圆/输入框内数字完整、无省略号。
3. **`.accessibility5`**：**允许省略号，不允许「被容器切掉」**（半个数字、字符贴边被 clip）。
   区分方法：`minimumScaleFactor` 触底产生的是省略号（可接受），固定 `frame` 产生的是硬裁（不可接受）。
   → 这也是 §四 优先修 R1–R5 的判据。

### 6.4 最终验收（用规则断言，不用快照数）

| 断言 | 期望 | 说明 |
|---|---|---|
| `数值裸值`（§6.1） | **2**，且必须是 X4 的那两处（`RestingHRIntradayChart`、`HRVView`） | 除这两处外冒出 1 处即漏网。本文件最后一次核对：**2**，文字类实质已清零 |
| 图标剩余（去掉 `Image` 判断重跑） | **28** = E2(20) + E3(8) | 这两组是**故意留着**的，不是漏改。多于 28 说明 E1 没收干净，少于 28 说明有人动了豁免 |
| `变量尺寸` 全部可被声明解释 | 100% | 声明总数随施工变化，**不设绝对值**（最后核对：24 处调用） |
| 开放风险项 | **0** | R1–R11 已闭环；**R12 的 5 处封顶范围仍需修** |
| AX5 层级不倒挂 | 100% | 同一张卡内主数值字号 > 任何说明文字（§四 R12 的单测） |

**只要这四条同时成立，P1-9 就算清完** —— 不看 `@ScaledMetric` 有多少个，也不看 `.system(size:)` 总数降到几。

---

## 附：本规则不做什么

- 不改任何业务代码（唯一写入的是本文件）。
- 不重命名 `AppType` 现有 7 档（0 引用的改名成本 > 收益；`body`=15pt 的陷阱靠 §0.3 注释兜住）。
- 不动 `AppTheme` 的圆角 / 间距 / 配色刻度 —— 那是另一条线。
- 不规定 R1–R11 的唯一改法：给了判据和下限，壳层实现由前端定。

---

## 七、R13 · 封顶档位与环径（真机验收后修正，**优先级高于 §四 R12 的档位部分**）

> 背景：真机（iPhone 15 Pro Max，430 × 932）验收最大字号档，反馈「做那么大，好丑」。
> 详细评审（含首页头图）见 `.design/TODAY_REVIEW.md`。**本节只改档位与几何，不改结构。**
> 换算口径：Apple Dynamic Type 官方字号表；自定义基准按 `@ScaledMetric(relativeTo:)` 的档位比例换算；
> 数字宽度按 SF Rounded 等宽数字 ≈ 0.58 em 估算（**前端请在 Preview 实测一次**）。

### 7.1 三条原则（比数值更重要，数值是它们的推论）

1. **展示型数值不需要放大到 1.4 倍。** 它本来就是页面上最大的字；AX 用户要放大的是**正文**。
   `accessibility1`（1.41–1.55×）换来的是溢出和"被暴力放大"的观感，零可读性收益。
2. **`@ScaledMetric` 只用于文字，不用于几何。** 环直径、线宽、底座尺寸永远不跟字号走——
   它是比例可视化，放大 1.41× 不增加任何信息，只吃屏高。
3. **封顶只关「数值 + 它的属性词」，句子必须出笼。**
   - 属性词（`较好` / `状态分` / `ml` / `数据完整度`）→ 与数值同比例，留在封顶内；
   - 句子（`实际年龄 …· 各项影响合计 …` / `已跳过：…` / notes / 免责说明）→ **不封顶**，放到 AX5。
   - **§四 R12 的档位判断作废**：R12 说"把封顶上移到整卡"是对的（修层级倒挂），但**整卡的句子被一起锁死在 AX1 是错的**。R13 把封顶收回到"数值单元"，句子单独出笼。

### 7.2 档位：`accessibility1` → `xxxLarge`（6 处）

| # | 位置 | 单元内元素 | 基准 | AX1（旧） | xxxLarge（新） | 容器内宽 | 新值三位数宽 |
|---|---|---|---:|---:|---:|---:|---|
| 1 | `ScoreRing` | 数值 `.largeTitle`（语义字体） | 34 | 40.0 | 环内宽 108 | 78.0 ≤ 108 |
| 2 | `MetricRing` | 数值 `@.title2`（P1 子视图） | 26 | **31.54** | 88 | 61.5 ≤ 88 |
| 3 | `ActionView` | 状态分 `@.title2`（P1 子视图） | 26 | **31.54** | 70 | 61.5 ≤ 70（**余量仅 8.5，全组最紧**） |
| 4 | `BodyAgeDetailView` | 年龄 `@.largeTitle`（P1 子视图） | 50 | **58.31** | 内圈 212 | 「36.2」实测 **131.3 ≤ 212**（余 38%） |
| 5 | `FoodRecognitionView` | 单餐评分 `@.largeTitle`（P1 子视图） | 72 | **84.14** | 卡内 362 | 整行实测 **332.0 ≤ 362**（余 30，不反缩） |
| 6 | `ActionCheckInSheet` | 饮水量 / 手输 | 64 / 50 | **74.75 / 58.31** | 362 / 框 151.7 | 194.3 ≤ 362 / **151.6 vs 151.7 = 余 0.1** |

> **这一列全部是实测值，不是比例推算。** 三次口径变更记录：
> ① `@ScaledMetric(relativeTo:.title2)` 基准 26 > 档位默认 22 时走另一条曲线，不是 `title2` 的 1.545（我最初算成 33.1）。
> ② 也不是 `largeTitle` 的 1.176（我第二次算成 30.7）。实测收敛到 **31.54**（相对基准 **1.213**）。
> ③ 50 / 64 / 72 三档按 1.176 推的 58.8 / 75.3 / 84.7，实测 58.31 / 74.75 / 84.14，差 <1%，不影响结论。
> **数字宽度口径同时更正：SF Rounded bold 等宽数字实测 ≈ 0.65 em**（上一版写 0.58 em 偏低）。三位数 = 1.95 em，四位数 = 2.60 em。

改法：`.dynamicTypeSize(...DynamicTypeSize.accessibility1)` → `.dynamicTypeSize(...DynamicTypeSize.xxxLarge)`。

### 7.2.1 【前置条件 P1】封顶对 `@ScaledMetric` **不生效**

`.dynamicTypeSize(...)` 改的是**它包裹的子树**的 environment；`@ScaledMetric` 是 View 的**属性包装器**，
在 body 求值时读的是 **View 自身**（父级给的）的 environment —— 同一视图体内写的封顶管不到它。

| 数值来源 | 封顶是否生效 | 涉及 |
|---|---|---|
| 语义字体（`AppType.rounded(.largeTitle)`、`.font(.caption)`） | **生效** | `ScoreRing` 数值、各卡 caption / 句子 |
| `@ScaledMetric` 算出的 `CGFloat` | **不生效** | `MetricRing` 26 / `ActionView` 26 / `BodyAge` 50 / `FoodRecognition` 72 / `CheckIn` 64,50 |

**实测**：`MetricRing` 封顶内外高度完全一致（26pt 在 AX1 下始终是 **36.7**，不是 33.1）。

**修法**：把「数值 + 属性词」抽成独立子视图，**封顶加在子视图上**（样板 `MetricRing.swift` 的 `MetricRingValue`）：

```swift
private struct XxxValue: View {
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 26
    var body: some View { Text(...).font(.system(size: size, weight: .bold, design: .rounded)) }
}
// 调用处
XxxValue(...).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
```

- **不要**用 `UIFontMetrics` 手动 `min()` 封顶：读不到 `.dynamicTypeSize` 的 override，Preview 里没法验。
- **不要**改成语义档替代：72/64/50/26/30/32 都不等于任何档位值，换过去会改默认字号。
- **进度：6 处全部落地。** 子视图：`MetricRingValue` / `BodyAgeRingValue` / `ActionStateRingValue` / `IntakeAmountValue` / `DrinkVolumeInputRow` / `MealScoreNumber`。
- **验证口径**：`.large` 逐点等于基准（默认零变化）、**AX1 = AX3 = AX5**（真封顶）。两条同时成立才算过。

**数值口径以实测为准**（见 §7.2 表下的三条记录）。核心一句：**涉及渲染尺寸的不要算，量。**

**为什么不是 `accessibility2`**：1.53× 修不掉——`ActionView` 的 88pt 环在 AX1 已经 69.9/70 顶死。
**为什么不是 `large`（完全不放大）**：数值也该有反馈，`xxxLarge` 的 1.18× 是"放大了但没脱离常规排版"的最后一档。

### 7.3 封顶范围：句子出笼（4 处）

| 位置 | 现在被错误封顶的句子 | 改法 |
|---|---|---|
| `BodyAgeDetailView.swift:69-79` | `实际年龄 …`、`notice` | `:83` 下移到 `ZStack`（`:36-66`） |
| `ActionView.swift:849` | `overviewHeadline(...)`、`已跳过：…` | `:860` 只包左侧环 + `完整度` 列 |
| `FoodRecognitionView.swift:2019-2030` | `notes` 列表、免责说明 | `:2037` 只包评分 HStack（`:1999-2010`） |
| `ActionCheckInSheet.swift:786` | `"这次喝了多少毫升？"` | 只包 `HStack`（步进 + TextField + 单位） |

**副作用**：AX5 会出现「40pt 数字 + 53pt 句子」。**不是倒挂**——句子在环外、独立成行，
数字仍有环 / 语义色 / 粗体三重标识。`§四 R12` 那条单测的**比较对象改为「同一视觉单元内」**两个字号，
跨单元不作比较。

### 7.4 环径：删掉 `@ScaledMetric`

| 位置 | 现状 | 改成 |
|---|---|---|
| `BodyAgeDetailView.swift:12` `ageRingDiameter` | `@ScaledMetric(relativeTo:.largeTitle) = 236` | **固定 `let = 236`** |
| `BodyAgeDetailView.swift:13` `ageInnerDiameter` | 同上 `= 212` | **固定 212** |
| `ScoreRing.swift:52` / `MetricRing.swift:49` / `ActionView.swift:819` | 已是固定 `minWidth` | 保留，**另加 `.aspectRatio(1, contentMode: .fit)`** 保证万一内容变大也是正圆 |

AX1 下若不改：236 × 1.412 = **333pt = 屏宽 77% = 内容宽（398）的 84%**，
把 `speedCard` / `factorsCard` / `disclaimerCard` 全部推出首屏 —— 这是"好丑"的最大单一来源。
数字封到 1.18×、环涨到 1.41×，就是「小字装大碗」。**两者必须同向不动。**

### 7.5 新增硬指标（并入 §6.4 最终验收）

| 断言 | 期望 |
|---|---|
| 展示型数值的渲染宽 | **≤ 容器可宽 45%，且 ≤ 屏宽 40%**（超了 = 基值或封顶档选错）。**只约束与文字同行的数值单元**；环内独占的数值（`ScoreRing` 78/108 = 72%）不受此限 |
| 数字宽度口径 | **0.655 em/位**（实测；三位数 1.965 em，四位数 2.62 em）。**任何"余量"结论必须用实测复核，不许推算** |
| 余量判定 | **≤ 5% 一律按"不足"处理**，不许写"刚好"。0.005 em/位 的误差在四位数上就是 1pt，正好跨边界（实例：手输框按 0.65 em 算出 0.0，实测 −1.0） |
| 余量判定落在哪一档 | **写"整行/整卡预算"时，必须点名撞墙的是哪一档。** 通常不是默认档，是最大档（实例：输入行加 B6 的 44 命中区后，`.large` 余 18.1% 安全，**xxxLarge 余 7.4% 进"要盯"区间**） |
| 预算必须绑定实现路径 | **同一处若有两种实现写法，预算要按路径分别给，不许复用。** 实例：B6 走 `minWidth:44` 时 xxxLarge 余 7.4%，改走 `.padding(4)`（外框 48）就变 5.2%，贴着红线。**数字绑在路径上，换个写法就得重算** |
| 渲染数字的三态标注 | 每个写进规范的数字必须标 **实测 / 估算 / 待实测** 之一；**标「估算」的必须附一句「若实测偏差 5%，结论是否改变」** |
| 哪类必须实测 | **结论对偏差敏感的一律实测**；不敏感的可以估。<br>判据：33.1 vs 31.5 → 环内 70 都装得下，**不敏感，可估**；0.0 vs −1.0 → 「刚好够」翻成「溢出」，**敏感，必须量** |

> **三态标注的来源**：这一轮错了四次（椭圆、33.1、30.7、0.65 em），共同点不是"算错"，而是**把"结论对偏差不敏感"当成了敏感**。
> 一律写「待实测」会让协作方去证伪一堆不影响决策的数；正确做法是**先判敏感度，再决定要不要量**。
> 这条由前端在 B6 复核时提出，采纳。
| 固定宽度框 + 数字（`TextField` / `frame(minWidth:)`） | 数字宽 ≤ 框宽 **× 0.85**。`ActionCheckInSheet` 手输框原 130pt 装四位数（131.0）**溢出 1pt**，已改 `fieldWidth` → **150**，实测余量 +19.0 / +22.8 |
| `@ScaledMetric` 用在 `CGFloat` 几何上（直径/线宽/固定底座） | **0 处**。`grep -n "@ScaledMetric" \| grep -i "diameter\|width\|height\|lineWidth"` 必须为空 |
| 封顶范围是否含「句子」 | **0 处**。封顶内只允许数值 + ≤12pt 级属性词 |

### 7.6 与 §四 R12 的关系（别按旧档位施工）

R12 的**结论（封顶范围要盖住同单元文字）仍然成立**，只有**档位（`accessibility1`）作废**，
并且**"整卡封顶"这个做法要收回成"数值单元封顶"**。
按 R12 原文施工过的 5 处（R1/R2/R3/R4/R10 对应的 `.dynamicTypeSize`），
本轮按 §7.2 换档位、按 §7.3 收范围，**不要重做结构**。

---

## 八、R14 · 环被拉成椭圆（P0，**先于 R13 修**）

> 症状（用户真机原话）：「评分环变得好大，而且好细。」
> 结论：**这不是字号问题，是 §四 R1/R2/R3 的改法引入的几何 bug —— 而且它在默认字号下就已经存在。**

### 8.1 机制（实测，不是推测）

`frame(minWidth:minHeight:)` **只给下限，没给上限**。环的 `ZStack` 里装的是 `Circle()`（Shape 无固有尺寸 → 可伸缩），
父 `HStack` 又常带 `.frame(maxWidth: .infinity)`，判定它"可伸缩"，就把余量**全部分给它** → **方形跟着宽度等比变大**：

```
ScoreRing   132 → 173 × 173（1.31×），lineWidth 12 → 占比 12/173 = 6.9%（原 9.1%）
MetricRing  108 → 167 × 167（1.55×），lineWidth 10 → 占比 10/167 = 6.0%（原 9.3%）
ActionView   88 → 大概率零变化（同行有 Spacer(minLength:0) 先吃余量），改固定 88 无风险
```

宽度来源：`BriefingDetailSheet` 的 `HStack(spacing:12)` 每环分到 **173**（卡内 358）；
`SleepDayView` / `SleepCardView` 的 `HStack(spacing:24)` 每环分到 **167**。

**直径被放大 1.31–1.55 倍、线宽是常量没跟着放大** = 「又大又细」。两个症状同一根因。

> **实测佐证（前端在测试进程里量的，非截图）**：
> `PROBE minWidth 版单环总高 = 195.67`，`固定宽高版单环总高 = 154.67`，差 **41 = 173 − 132** —— 直径确实涨了 41，线宽没涨。
> **对上一版"椭圆 / 跑道形 / 宽高比"表述的更正**：`Circle()` 在非方形 rect 里画的是**内接正圆**，形状一直是正圆，从来没有被压扁。
> 结论（缺 upper bound）不变，只是"大"的机制是**等比放大**，不是横向拉伸。

### 8.2 顺带否掉一个错误假设

「大字号下文字把圆撑大」**在算术上不成立**：

| 档位 | 数字 pt（行高） | 环内标签 pt（行高） | 合计 | 132 高的圆 |
|---|---:|---:|---:|---|
| `.large` | 34（41） | 12（14） | **55** | 装得下 |
| AX1 | 48（58） | 17（20） | **78** | 装得下 |
| AX5（完全不封顶） | 64（77） | 23（27） | **104** | 装得下 |

**文字从来没有撑破过任何一个环。** 环是被横向拉宽的。所以修复方向不是"给文字让位"，是"给环封顶宽"。

### 8.3 改法（3 处，一处一行）

| 位置 | 现在 | 改成 |
|---|---|---|
| `ScoreRing.swift:52` | `.frame(minWidth: 132, minHeight: 132)` | `.frame(width: 132, height: 132)` |
| `MetricRing.swift:49` | `.frame(minWidth: 108, minHeight: 108)` | `.frame(width: 108, height: 108)` |
| `ActionView.swift:819` | `.frame(minWidth: 88, minHeight: 88)` | `.frame(width: 88, height: 88)` |

**`lineWidth` 一条都不改。** 比例本来就是对的（132↔12 / 108↔10 / 88↔9），恢复显式宽高后自动回到 9.1% / 9.3% / 10.2%。

**`aspectRatio(1, .fit)` 救不了，别加**：它的落点仍然是父容器给的那个宽度（实测同为 173），等于没修。

**状态**：3 处已落地（`ScoreRing:55` / `MetricRing:37` / `ActionView:821`），`grep "minWidth: 132|108|88"` → 0 处残留。
**不需要"线宽按直径比例算"的公式** —— 见 §8.4。

### 8.4 为什么不做"线宽 = 直径 × 比例"（方案 B）

B 的正确形态是 `diameter = min(base × scale, maxDiameter)`、`lineWidth = diameter × 0.0909`。
但 `maxDiameter` 只能是 `HStack` 能分到的宽度（179），而 `132 × 1.18 = 156 < 179` ——
**B 的上限算出来就是 156，等价于 A 的"不放大 + 封顶在 xxxLarge"**。
成本：3 个 `@ScaledMetric` + 3 个比例常量 + 3 个上限常量 = 9 个新数字；
收益：直径 +24pt、线宽 +2.2pt，**而环的大小对数字可读性零影响**（数字大小由封顶档决定）。
→ **选 A：环是固定尺寸的图形，不随辅助字号放大。**

### 8.5 新增回归判据

| 断言 | 期望 |
|---|---|
| 环的尺寸声明方式 | **只能是 `frame(width:height:)`**；祖先里出现 `frame(minWidth:` 即报错。`aspectRatio(1,.fit)` 不算修（落点仍由父级宽度决定） |
| 环的宽高比 | 恒为 1:1（`frame` 之后不再有可伸缩父级分配） |
| `lineWidth / diameter` | 132↔12(9.1%)、108↔10(9.3%)、88↔9(10.2%)、236↔11(4.7%)、252↔18(7.1%)；**允许偏差 ±0.3pt，不允许出现新的常量** |
| 环内文字在 `xxxLarge` 下的宽度 | ≤ 环内宽 × 0.85（132 环：40pt 三位数 69.6 / 108 = 64%） |

### 8.6 与 R13 的执行顺序

**R14（§八）必须先修**：它是几何错误，修完才谈尺度。
R13（§七）的封顶档位与环径固定紧随其后。
B1（AX3 降级为横向进度条）可以延后到前两项复验通过再排。
