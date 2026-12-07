# 功能机会盘点（基于代码事实，非臆测）

> 2026-12 产品视角盘点。事实基础：HealthKitService / HealthTypes（读写类型清单）、Scoring 全套引擎、SyncCoordinator / WaterMerge、SwiftData 模型（ActionCheckIn / DailyScore / DailyMetrics / MoodEntry）、Features 各页、HealthyWatch 全部视图、全工程通知/后台任务检索。
> 结论标注规则：【已存在】数据/能力已在代码里；【需小改造】改 1–2 个文件内可完成；【需大改造】新 target / 新权限 / 跨端通道；【需验证】不确定，附验证方法。

---

## O1. 智能晨报/晚间回顾主动推送（本地通知）｜成本 S–M

**用户收益**：数据早已算好，但用户不打开 App 就什么都拿不到——通知把「今天该注意什么」送到锁屏上。
**事实**：BriefingService（LLM 晨报）与 DailyScore 全套评分已存在；全工程 **0 处** `UNUserNotificationCenter`，无本地通知、无 BGTaskScheduler。
**依赖**：本地通知调度【已存在（iOS 系统能力，未使用）】。**需验证**：通知触发时刻（如早 8 点）当日数据是否已同步——晨报正文若基于昨日数据，需明示口径或改为「昨日回顾」；验证方法：检查 SyncCoordinator 触发时机 + 真机测一次后台同步耗时。
**风险**：LLM 晨报需联网生成，通知里只能放预先算好的摘要；LLM 部分留给打开 App 后的详情页。

## O2. iPhone 主屏小组件：今日饮水/咖啡因进度 + 一键打卡｜成本 M

**用户收益**：喝水是全天最高频动作，现在从锁屏到打卡要解锁 → 开 App → 行动页 → 打卡页 4 步；小组件 1 步。
**事实**：工程只有 4 个 target（iOS App / 测试 / 手表 App / 手表小组件），**iPhone 端无小组件**。手表侧 WaterWidget（纯动作 + LogWaterIntent 写 HealthKit）已验证了「小组件 + App Intent + App Group」这套模式。
**依赖**：新建 widget extension target【需大改造（新 target）】；主 App 需开 App Group 让小组件读当日量【需验证：Config/Healthy.entitlements 当前是否已含 App Group；手表端 group.cn.rw.healthy.watch 已在用，模式可复制】。饮水/咖啡因合并总量在 DailyMetrics（waterTotalMl / dietaryCaffeineMg）【已存在】。

## O3. 身体年龄趋势线（回算历史）｜成本 S–M

**用户收益**：用户刚把身体年龄做成数字主角，但现在只有一个「今天的数」——看不到它是 30 天变好还是变差，重设计的价值打了折扣。
**事实**：BodyAgeEngine 是纯函数，输入是 DailyMetrics 历史快照（HealthProfileView.swift:105–114）；当前只对「现在」求值一次，不落库、无历史序列。「衰老速度」卡片显示「基准 · 数据积累中」（BodyAgeDetailView.swift:110）。
**依赖**：引擎与快照【已存在】；对近 60–90 天逐日回算 + 存储结果【需小改造】。回算口径需与现值一致（同一引擎同一基线规则），架构师确认基线是否随回算窗口变化。

## O4. 今日页饮水/咖啡因紧凑进度条（展示 + 一键 +ml）｜成本 S

**用户收益**：不用跳去行动页就知道今天喝够没有，顺手点一下就记一杯。
**事实**：TodayView.swift:759 有明确注释「饮食与饮水只在『行动』页维护，首页指标详情不再重复展示」——这是**既有的设计决策**，本条是与它冲突的提案：不搬营养详情，只加一条只读进度 + 单个快捷按钮。
**依赖**：waterTotalMl / dietaryCaffeineMg【已存在】；打卡写入走现有 ActionCheckIn 管道【已存在】。
**前置**：需先向用户/设计师确认是否推翻原决策——若不推翻，退路是做成「行动页水卡在首页的建议卡里露出状态」。

## O5. 心理状态（感受）打卡入口前置｜成本 S

**用户收益**：用户情绪低落时不用去洞察页翻三层才找到记录入口。
**事实**：stateOfMind 双向读写已通（HealthTypes.swift:39/89，写回健康 App 心理状态）；MoodEntry 模型存在；InsightsView.swift:568 文案自曝「过去 60 天里，你记录了 0 天感受。可以在健康 App 的『心理状态』或这里本地记录」——数据链路完好，只是入口埋在洞察深层。
**依赖**：全部【已存在】，只需把打卡入口提到首页/行动页并复用 MoodRecordSheet（Action/ 目录下已有）。

## O6. 行动洞察反哺首页建议（闭环收口）｜成本 S

**用户收益**：App 已经算出「符合『睡够 7 小时』的日子压力平均低 N 分」，但这句话藏在洞察页第三层；把它放到用户每天看的地方，数据才变成行为改变。
**事实**：ActionImpactEngine 已实现 30 天窗口、显著性门槛（<2 无差异 / ≥7 中 / ≥15 大）、每组最少天数校验（ActionDetailView.swift:199）；TodayView 已有 adviceCard 承载建议文案。
**依赖**：全部【已存在】，把 InsightsDerived 的 impact 排序结果喂给 adviceCard 作为候选文案【需小改造】。注意沿用现有「相关不等于因果」的免责措辞。

## O7. 手表打卡即时回传手机｜成本 S–M

**用户收益**：在手表上打的卡，回到手机立刻能看到，而不是等 HealthKit 云同步的未知延迟。
**事实**：WatchConnectivity 通道已建但**单向**：WaterGoalWatchSync（iPhone→手表推目标，updateApplicationContext）；手表打卡走手表本地 HealthKit 写入，手机端靠 SyncCoordinator/WaterMerge 读外部样本合并（externalWaterMl）——跨设备同步时效依赖系统，不可控。
**依赖**：WCSession 双端类【已存在（单向版）】；反向把手表打卡经 applicationContext/userInfo 回传 + 手机端去重合并【需小改造】，去重键可复用 ActionCheckIn.linkedWaterSyncID 模式。
**需验证**：手表本地写入是否已带 syncIdentifier 供手机端排除重复（读 HealthKitService 样本过滤逻辑）。

## O8. 常吃食物一键复打卡｜成本 S–M

**用户收益**：每天吃得差不多的人，午饭不用再拍照识别一遍，点一下常吃清单就记完。
**事实**：FrequentFood 模型存在，识别保存时自动入库（FoodRecognitionView.swift:771 写入）。**需确认**：FoodLibraryView / 打卡流程是否已有「从常吃库直接发起补记」的入口（检索到的 FrequentFood 引用只有写入处）；若无入口则本条成立。
**依赖**：营养数据在 FrequentFood.nutrition【已存在】；复打卡走 ActionCheckIn meal 管道【已存在】。

---

## 排序依据（用户日价值 ÷ 成本）

| 序 | 机会 | 成本 | 依赖现状 | 日价值来源 |
|----|------|------|----------|------------|
| 1 | O1 晨报/回顾通知 | S–M | 数据已有，通知能力未用 | 被动价值：不用打开 App |
| 2 | O2 iPhone 小组件 | M | 模式已被手表侧验证 | 最高频动作的路径压缩 |
| 3 | O4 首页饮水进度条 | S | 全部已存在（但有设计决策冲突） | 高频动作 |
| 4 | O5 心情打卡前置 | S | 全部已存在 | 打卡→洞察闭环 |
| 5 | O6 洞察反哺建议 | S | 全部已存在 | 数据→行为闭环 |
| 6 | O3 身体年龄趋势 | S–M | 引擎+快照已有，需回算 | 放大刚完成的重设计 |
| 7 | O7 手表打卡回传 | S–M | WC 通道已有（单向） | 跨端体验 |
| 8 | O8 常吃食物复打卡 | S–M | 需确认入口是否已存在 | 每日重复动作 |

## 远期（不进当前免费单机范围）

- 云同步/账号体系/第三方接入：超出定位，单独立项再议。
- HealthKit 后台投递（enableBackgroundDelivery）驱动的实时刷新：当前仅前台 HKObserverQuery（water/caffeine 两类）；开启后台投递需配 Background Modes 权限，且与 O1 的数据新鲜度问题耦合，留待架构师评估。
