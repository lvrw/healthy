# Healthy iOS 应用全面代码审查报告

- 审查日期：2026-12-01
- 审查基准：工作区当前状态（HEAD `afe2b23` + 11 个未提交修改，238 insertions / 55 deletions，集中在食物识别与睡眠分析）
- 规模：354 个 Swift 文件 / 约 53,340 行；4 个 target（Healthy / HealthyTests / HealthyWatch / HealthyWatchWidget）
- 方式：架构、QA、设计、产品、数据链路 5 个维度并行只读审查 + 机械指标扫描；未启动模拟器、未做真机渲染验证
- 说明：所有条目均给出**文件:行号**，标 `[待核实]` 者为静态审查无法最终确认、需真机或运行态复核

---

## 总览

| 等级 | 数量 | 定义 |
|---|---|---|
| P0 | 2 | 会真实丢失用户数据 / 主流程走不通 / 用户被明确误导 |
| P1 | 12 | 数据口径错误、静默失败、崩溃风险、无障碍关键缺失 |
| P2 | 18 | 性能卡顿、体验断点、一致性缺陷、重复计费 |
| P3 | 9 | 可维护性、规范、日志安全、生成痕迹 |

**总体结论**：没有发现必现的 App 级崩溃（4 处 `try!` 均在 `#Preview`，数组下标基本有守卫，未见硬编码密钥，endpoint 强制 HTTPS），评分引擎与配置设计质量较高（纯函数、依赖方向正确）。主要风险集中在三处：**手表/健康 App 写回链路的静默失败与丢数据**、**主线程重计算与超大 View 的职责膨胀**、**设计系统（Dynamic Type / 对比度）在被辅助用户群上的可用性**。上线裁决：**不建议直接交付**，先清 P0 与 P1 中的数据一致性项。

---

## P0 — 关键（优先修复）

### P0-1 手表待补写队列在写成功前被清空，丢数据
- **位置**：`HealthyWatch/.../WaterShared.swift:32-37`；`AppEnvironment.swift:64-69,44`
- **影响**：一杯水永久丢失。授权未授予 / 写入失败时错误被 `try?` 吞掉，但 ID 已从队列抹掉，无重试
- **原因**：`onAppear` 直接 `refresh → drainPendingWater`，`takePending()` 先清空整个队列再 `try? await saveCup`；组件路径 `LogWaterIntent.swift:17-21` 反而是成功才 `removePending`，两条路径语义不一致
- **建议**：逐条写成功后再 `removePending`，失败保留并下次重试；统一两条路径的成功语义

### P0-2 空态承诺"载入示例数据"，正式版根本没这个按钮
- **位置**：`TodayView.swift:246`、`TrendsView.swift:65`、`HealthProfileView.swift:173` vs `DataSettingsView.swift:23-31`（`#if DEBUG`）
- **影响**：拒绝授权或首启无数据的新手，按提示去「设置 → 数据管理」找不到入口，三个空态同时误导，卡死在首次体验
- **原因**：空态文案在正式构建里引用了仅 DEBUG 存在的功能
- **建议**：非调试版删除该文案，或把按钮开放给正式版（推荐后者，可显著改善冷启动体验）

> 附注：QA 独立裁决为"无 P0 崩溃"；本 P0 是按**数据丢失 / 主流程阻断 / 用户被明确误导**的业务口径从 P1 提升，非崩溃口径。

---

## P1 — 高

### P1-1 膳食对账重复样本删不掉
- **位置**：`HealthKitService.swift:1065-1073`
- **影响**：值一致的重复膳食样本永远残留在健康 App，营养按重复值累加、评分失真
- **原因**：过滤条件 `purgeIDs.contains(localID) && deleteUUIDs.contains(uuid)`；重复样本的 syncID 既不在 rewriteIDs 也不在 orphanIDs，左侧为 false 被整段跳过；对照 Water 版 `888-896` 用 `|| duplicateUUIDs.contains(uuid)` 单独处理
- **建议**：改为 Water 版同款 `||` 逻辑，用 `plan.toDelete` 的 uuid 直接过滤

### P1-2 后台同步一致性靠"静默吞错"维持
- **位置**：`SyncCoordinator.swift:103-105,264`
- **影响**：对账失败（无写权限）时本地已改、HealthKit 未同步，双向分叉且无重试 / 无告警；用户以为同步成功
- **原因**：`reconcileWater()` / `reconcileMeals` 用 `try?` 与 catch-all 仅写状态文案，`WaterMerge` 已先落库
- **建议**：失败回滚或标记待同步队列，下次补做；写回失败写入 `WaterSyncStatus` 失败态并在 UI 暴露

### P1-3 本地写入静默吞异常，且删除失败仍继续删健康 App 样本
- **位置**：`ActionCheckInSheet.swift:530,554,590,591`；`FoodRecognitionView.swift:899-902`
- **影响**：磁盘满 / 上下文校验失败 / 并发写时无任何提示；`delete` 失败直接 return 但仍继续走健康 App 删样本分支（:904），两端不一致
- **原因**：全用 `try? context.save()`，无错误捕获
- **建议**：捕获错误并回滚内存删除，给用户可见失败态；只在本地成功后触发外部写回

### P1-4 聊天失败回退造成重复计费（合并 QA + 数据链路两处发现）
- **位置**：`ChatService.swift:153-171,165-177`；`LLMClient.swift:88-98`
- **影响**：SSE 空流 / 限流 / 超时后改走 `complete()` 再发一次计费请求，双扣 token；`invalidRequest` 时 jsonMode 重试同一 POST（非幂等）
- **原因**：失败回退未按错误类型区分，重试未限定只读幂等场景
- **建议**：429 / 超时 / 网络失败不自动重发；重试仅用于只读且带退避上限；重复计费需用户知情

### P1-5 `uniqueKeysWithValues` 假定 dayKey 唯一，SwiftData 无唯一约束
- **位置**：`WaterMerge.swift:197`；`SyncCoordinator.swift:81,217`；`ScoreStore.swift:86`
- **影响**：并发同步 / 合并插入同 dayKey 行时直接 crash
- **原因**：`uniquingKeysWithValues` 遇重复键会 trap，而数据层没有唯一约束保障
- **建议**：改 `uniquingKeysWith` 合并策略，或加唯一约束 + 去重写

### P1-6 "今日"取最大 dayKey 而非当日 key
- **位置**：`TodayView.swift:34-35`（对比 `todayReportRow` :914 是过滤的）
- **影响**：跨时区 / 存在未来日期行 / 未跨天同步时，首页把别日数据当今日展示
- **原因**：`todayScore/todayMetrics = scores.first`（按 dayKey 逆序），未按 `DayKey.key(for: .now)` 过滤，口径与报告行不一致
- **建议**：统一按 todayKey 精确匹配，取不到走空态

### P1-7 晨报自动生成一次性令牌过早消耗
- **位置**：`TodayView.swift:923-943,105-107`
- **影响**：冷启动且基线 < 3 天时，本次会话永不自动重试，智能解读静默不生成
- **原因**：`.task` 先把 `didAttemptAutoGenerate=true`（:925），随后 guard 因 `todayScore` 为 nil 或 `baselineDays<3` return
- **建议**：只在真正发起 generate 后才置位，或按 dayKey + 基线满足时重试

### P1-8 FAB ➕ 记录永远记到"今天"，与当前浏览日期脱节
- **位置**：`RootView.swift:388-395`（`let date = DayKey.startOfDay(.now)`）
- **影响**：在行动页切到 3 天前补记水，点 ➕ 选饮水，记录落今天；补记历史必须再改一次日期，且易错记
- **原因**：recordSheet 写死 .now，未接收当前标签页的 selectedDate
- **建议**：把当前页选中日期上提传给 recordSheet

### P1-9 全局 Dynamic Type 失效
- **位置**：`AppTheme.swift:193-204`；全库 120+ 处 `Font.system(size:)`；`ShareCardView.swift:70` 强制 `.dynamicTypeSize(.large)`
- **影响**：开启系统"更大字体 / 辅助字号"的所有页面文字纹丝不动，视力障碍用户看不了；8-9pt 图标符号（TodayView:333/349、ActionView:688/751 等）默认态已偏小
- **原因**：字号全部写死绝对 pt，未用语义字体或 `@ScaledMetric`
- **建议**：正文 / 标题改 `.body/.headline` 等语义字体，必须定量时用 `@ScaledMetric`，去掉强制锁死

### P1-10 浅色主题语义色文字对比度不达标
- **位置**：`AppTheme.swift:32-45`（green/orange/teal/sky/lav/pink/red 固定 RGB）；`TrendsView.swift:128/131/155`、`FoodRecognitionView.swift:418/579`、`ActionDetailView.swift:287/291`、`MoodRecordSheet.swift:17-24,43`
- **影响**：对白卡实测 1.76–3.02:1，均 < 4.5:1；警告 / 失败 / 日期文字不易读
- **原因**：彩色直接当文字前景，非 adaptive，浅色白卡上过亮、深色下也不跟随
- **建议**：文字一律用 `.primary/.secondary` 或加深变体；彩色只保留给图标 / 背景 / 进度条

### P1-11 记录后看不到反馈 + 行动详情记录页只读不能新增
- **位置**：`ActionCheckInSheet.swift:562-572`、`FoodRecognitionView.swift:587-593,683-685`；`ActionCardSheets.swift:61-64,128-137`、`IntakeRecordListView.swift:3-4,66-77`
- **影响**：保存后立即 dismiss，只靠杯子动画 + 震动；写回后台 Task 无回执，评分变化不提示，无法确认是否生效，导致重复点或放弃；详情页"喝水 / 咖啡因记录"只能看和删除，新增要退回底部 ➕ 多走 4 步
- **原因**：保存流程无结果回执，深层入口缺新增动作
- **建议**：保存后 toast「已记 +200ml，今日 850/1500ml」，写回成功/失败二次轻提示；记录页加"新增"按钮直接拉起 ActionCheckInSheet

### P1-12 授权被拒可无感跳过引导
- **位置**：`OnboardingView.swift:133-139`
- **影响**：授权步失败只出一行红字，底部"继续 / 开始使用"始终可点，进主界面后三个空态，用户不知道因授权被拒
- **原因**：授权失败未阻断主按钮
- **建议**：拒绝时把主按钮改为"去系统设置开启"，并说明跳过后哪些功能不可用

---

## P2 — 中

**性能 / 主线程**
- `BodyAgeEngine.swift:571-599`（samples 内循环调用 input :418 → recordedValue :1002，每次全量过滤排序）+ `HealthProfileView.swift:105`：84 天逐日重算呈 O(84×N×维度)，老用户进健康页卡顿。建议预排序一次复用、按 asOf 建索引。
- `BriefingService.swift:35-113,41-64`、`ChatService.swift:117`：`@MainActor` 上做全量 fetch + Baseline.compute + payload + sha256，生成简报时主线程阻塞达数百毫秒。建议计算抽后台，主线程只落库。
- `HealthKitService.swift:1262-1267`：每次打卡写回用 `HKObjectQueryNoLimit` 无 predicate 全量扫历史样本再本地过滤，耗时随数据量线性增长。建议用 syncIdentifier 谓词限定。
- `WaterMerge.swift:32/60/83/147`：merge 一次把 ActionCheckIn 全表 fetch 四次 + DailyMetrics 全表。建议单次 fetch 内存分组复用。

**结构 / 可维护性**
- `HealthKitService.swift:79` 起：1635 行 God object，授权 / 读取 / 写回 / 对账 / 观察 / 特征 / 流式全塞一个 actor。建议按 Reading/Sync/Observation 拆分。
- `FoodRecognitionView.swift`（2487 行 / 43 个 @State / 10 处 Task，recognize :364 内 fetch+AI、save :612 内 context.insert/save）：View 直接持有 ModelContext 与业务流，状态爆炸易竞态。建议抽 ViewModel/UseCase。
- `ScoringConfig.swift:79,90` 与 `IntakeEntries.swift:79,81`：饮水 1500、咖啡因 200 双写，仅靠注释维系，改一处评分与打卡判定即分叉。建议统一单一数据源。

**功能 / 体验**
- `MccafeCaffeineEstimate.swift:25-40` vs `DrinkIntakeEstimator.swift:23-39` vs 打卡页手填：咖啡因三套口径并存 `[待核实是否为有意]`，同一杯麦咖啡走不同入口记入不同 mg。建议建统一估算门面。
- `LLMClient.swift:88-98,355-359`：jsonMode 失败原样重试非幂等 POST；429 固定 700ms 单次重试，无 Retry-After / 退避。建议解析 Retry-After + 指数退避抖动。
- `FoodRecognitionView.swift:1683-1707` + `LLMClient.swift:50-51`：识别无取消（90s/120s 超时），退出 sheet 仍在跑，失败仅一行橙字无重试入口。建议绑定 sheet 生命周期取消 + 失败重试按钮。
- `FoodRecognitionView.swift:152/169` + `LLMClient.swift:443`：最多 9 张全分辨率 JPEG0.7 直接 base64，请求体可达数十 MB（`persistablePhoto(:735)` 只用于存储未用于上传）。建议上传前缩到长边 1600 并限总字节。
- `ActionCheckInSheet.swift:519`：打卡数量仅校验 isFinite 与 >0，超长数字（如 1e308）可写入污染总量与评分。建议按 kind 设合理上限。
- `CameraImagePicker.swift:16-27`、`FoodRecognitionView.swift:138/1455`：只判 `isSourceTypeAvailable`（硬件），未判 `authorizationStatus`；拒权后点拍照无"去设置"引导 `[待核实 iOS 版本表现]`。
- `TodayView.swift:510-516`、`ActionView.swift:682-693` vs `ChatService.swift:108`：跳过 AI 配置后"问问AI"入口仍显示，点推荐问题才报错。建议未配置时置灰并标"需先配置 AI"。
- `TrendsView.swift:119-131`：`chevron.left` 是 Button 但 action 空且 `.disabled(true)`，`chevron.down` 是裸 Image 无手势，制造错误可供性。建议到边界隐藏而非禁用占位，下拉箭头接真实日期选择或删除。
- `LogWaterIntent.swift:24`：手表 +300ml 用 `.result()` 无确认文案 / 触觉 `[待核实系统是否给反馈]`，重复点或不敢信。建议返回带确认文案的 IntentResult。
- `MoodRecordSheet.swift:17-24,43`：7 档颜色用系统色 + 一个硬编码 RGB，绕开 AppPalette，`:43` 把 `currentLevel.color` 直接当 label 前景，对比度预估 < 4.5:1 `[待核实需真机采样]`。

**响应式 / 一致性**
- 全库 0 处 `horizontalSizeClass / userInterfaceIdiom / isPad`：无 iPad / 横屏适配分支；固定尺寸 `TodayView.swift:149`（头图 250）、`RootView.swift:29`（菜单 268）、`AddButton:23`（58pt）在大屏可能失衡 `[待核实]`。建议按 size class 给两档值。
- `AppTheme.swift:191-205` 定义 7 档字号，实际出现 30+ 种裸值（8/9/10/11/13/13.5/…/72），同类卡片标题跨页不一。建议收敛到 ≤5 档全量替换。
- `AppTheme.swift:218` 全站单值 cornerRadius=22，局部又散落 9/10/16（ChartCallout:308、RootView:342、TrendsView:135）；`AppCardModifier`（:226-238）给所有卡片加阴影，ChartCallout（:310-314）描边+阴影叠加，长列表重绘成本高。建议建 R8/R12/R20 三档、阴影与描边二选一。

---

## P3 — 低

- `BodyAgeEngine.swift:1099`、`NutritionEngine.swift:155`、`NutritionValues.swift:156`：尾注 `// configured by qoder` 生成痕迹，不符合交付规范。建议清理。
- `MealScoringEngine.swift:222-233`：isHealthy 与 score 双口径，单餐分被 clamp 到 0-100，isHealthy 基于原始扣分，边界餐可能"分高却判不健康"。建议文档化或统一。
- `LLMStreamParser.swift:559`、`BriefingService.swift:379`：`try?` 吞流式块 / 分项 JSON 解析错，用户只看到内容缺失。建议至少计数告警。
- `HealthKitService.swift:369-379,452-481`：`withCheckedContinuation` 回调忽略 error 参数，权限 / 系统错误吞成 nil，UI 显示旧值。建议记录 error 并上报。
- `RootView.swift:74-109`：FAB 位置遍历私有 UIKit 类名（含 TabBar/Platter）+ 宽度启发式推算，iOS 大版本升级可能错位（有 21/62pt 兜底，风险可控）。建议加埋点监控读数失效。
- `FoodRecognitionView.swift:255/265,1580/1586,1632/1642`：`ForEach(indices)+remove(at:)`，删非末项后视图身份与实际元素错位、body 内 array[index] 可能越界 `[待核实复现]`；同文件 itemCard/removeItem :2367 已有 id 守卫，应统一为 `ForEach(items, \.id)`。
- `AppLog.swift:59-65,109-114`：步数 / 饮水 / 热量明文写 `Documents/healthy-debug.jsonl` 并经分享面板整体导出。建议导出前二次确认 / 脱敏。
- `ActionView.swift:476-499`：调试 print 输出饮食 / 饮水数值到控制台。建议改 appLog.debug 或删除；全库 print/NSLog 残留 14 处。
- 全局 `try? / fatalError / assert` 共 140 处，需抽查确认无关键路径被吞（本次已抽查到上述几处）。

---

## 测试盲区（37 文件 ≈ 340 个 @Test，全为引擎/模型纯函数；SmokeTests 仅 1+1=2）

最该补的 4 个：
1. `loadBriefingIfNeeded` 状态机（数据未就绪 / 基线<3 / 失败重试后自动生成）—— 直接覆盖 P1-7
2. `DayKey` 跨时区 / 夏令时与 `combinedTime()`（TodayView:610-622）跨天写入正确性 —— 覆盖 P1-6
3. `MealItem.compose / splitTitleAndRemark`（FoodModels:220-241）往返与脏数据
4. `WaterMerge / SyncCoordinator` 并发写与幂等（现有 WaterSyncReconcilerTests 未覆盖并发 push）—— 覆盖 P1-5

UI 层、打卡写回失败态、手表补写队列几乎无自动化测试，属于覆盖真空。

---

## 建议修复顺序（按收益/成本）

1. **P0-1** 手表补写队列成功后再删（改动小、防真实丢数据）
2. **P1-1** 膳食对账 `&&` → `|| + duplicateUUIDs`（对齐 Water 版，改动小、修数据失真）
3. **P1-3 + P1-2** 本地写入与写回失败可见化（一个失败态机制覆盖多条）
4. **P1-4 + P1-5** 重试去重计费 + dayKey 去重（防崩溃与资损）
5. **P1-9 + P1-10** 语义字体 + 文字前景收敛到 .primary/.secondary（无障碍硬伤，一次全局替换）
6. 再排 P1 其余与 P2 性能项

---

## 裁决记录

- **emoji 心情等级（MoodRecordSheet.swift:17-24）**：初版按团队 P0「禁 emoji 图标」报 P1，设计复核后判定为**内容型情绪取值**（借鉴 Apple 健康记录情绪），非功能图标，换 face.* SF Symbol 反而损失辨识度。**裁决：登记豁免，不作为问题项**。若后续严格执行 P0-1，再由设计出替代方案。
- **设置底部标签残留**：已核对 `AppTabBar.swift:18` + `RootView.swift:412-413`，确认无用户可见残留，无需处理。
- **去重合并**：写回失败静默吞（架构+数据链路+产品三处）合并为 P1-2；聊天/LLM 重复计费（QA+数据链路两处）合并为 P1-4；趋势页假可点（设计+产品两处）合并至 P2。
