import Charts
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var appModel
    /// O4 保守版：建议卡露出饮水 / 咖啡因状态后，点按切到「行动」标签去打卡维护。
    @Environment(AppTabState.self) private var tabState
    @Query private var scores: [DailyScore]
    @Query private var metrics: [DailyMetrics]
    @Query private var reports: [DailyReport]

    /// 今日页只回看最近 120 天（与全量同步窗口一致）。
    ///
    /// 原先三个 @Query 都是全量：历史行越多，冷启动首帧要 fault 的字段越多。
    /// 真机埋点里「今日 · 首帧阻塞」常态 170ms、最差 304ms，就是这段全量加载占住主线程。
    /// 120 天之外的记录只可能被趋势页 / 设置页用到，本页不需要。
    private static let recentDayLimit = 120

    init() {
        var scoreDescriptor = FetchDescriptor<DailyScore>(
            sortBy: [SortDescriptor(\.dayKey, order: .reverse)]
        )
        scoreDescriptor.fetchLimit = Self.recentDayLimit
        _scores = Query(scoreDescriptor)

        var metricsDescriptor = FetchDescriptor<DailyMetrics>(
            sortBy: [SortDescriptor(\.dayKey, order: .reverse)]
        )
        metricsDescriptor.fetchLimit = Self.recentDayLimit
        _metrics = Query(metricsDescriptor)

        var reportDescriptor = FetchDescriptor<DailyReport>(
            sortBy: [SortDescriptor(\.dayKey, order: .reverse)]
        )
        reportDescriptor.fetchLimit = Self.recentDayLimit
        _reports = Query(reportDescriptor)
    }
    /// 喝水目标 / 咖啡因上限与行动页共用同一组偏好（IntakeGoal 单一数据源），
    /// 用户在行动页改配置后本页状态行立即跟随。
    @AppStorage(IntakeGoal.waterDefaultsKey) private var storedWaterTargetMl = IntakeGoal.defaultWaterTargetMl
    @AppStorage(IntakeGoal.caffeineDefaultsKey) private var storedCaffeineLimitMg = IntakeGoal.defaultCaffeineLimitMg
    @State private var isGeneratingBriefing = false
    @State private var briefingError: String?
    @State private var didAttemptAutoGenerate = false
    @State private var currentSnapshot: CurrentStateSnapshot?
    @State private var isRefreshingCurrent = false
    @State private var currentError: String?
    @State private var currentUpdatedAt: Date?
    @State private var intradaySummary: IntradaySummary = .empty
    @State private var intradayError: String?
    @State private var showStressInfo = false
    /// 详情页入口：HRV 曲线进 HRV 详情，压力曲线 / 状态简介进压力详情。
    @State private var detailMode: DayDetailMode?
    /// P1-9：趋势卡指标值 30pt（原 AppType.display(30)）落在档位空隙，等比保留。
    @ScaledMetric(relativeTo: .title) private var trendMetricSize: CGFloat = 30
    @State private var showShare = false
    @State private var showBriefingDetail = false
    /// 设置入口已从底部菜单栏移到今日页右上角。
    @State private var showSettings = false
    /// 首页刷新按钮：一次拉取健康数据、重算此刻状态与日内压力。
    @State private var isRefreshingAll = false
    /// 手动标记「当天数据不全」的面板。
    @State private var showIncompletePicker = false
    /// O6：行动洞察引擎已算出的结论转成的建议卡洞察行；无结论（不足 14 天 / 无显著差异）时为 nil，不渲染。
    @State private var insightLine: AdviceInsight.Line?

    /// 当日数据必须按 todayKey 精确匹配，不能取 dayKey 最大行：
    /// 跨时区、存在未来日期行或未跨天同步时，最大行可能不是今天（与 todayReportRow 口径一致）。
    private var todayScore: DailyScore? { scores.first { $0.dayKey == todayKey } }
    private var todayMetrics: DailyMetrics? { metrics.first { $0.dayKey == todayKey } }

    /// 系统根据今天的原始快照判定为不全的数据源；仅供标记面板提示，不参与评分。
    private var incompleteSourcesDetected: Set<MetricSource> {
        guard let metrics = todayMetrics else { return [] }
        return Set(
            ScoreSupport.availableSources(
                metrics.snapshot,
                history: self.metrics.dropFirst().map(\.snapshot)
            ).missing
        )
    }

    /// 手动标记变更后重算评分；ScoreStore 内部会合并短时间内的重复请求。
    private func recomputeScores() {
        Task { @MainActor in
            try? await ScoreStore.recomputeAll(in: context)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    pageHeader
                    // H3：状态色卡 = 第一张卡。无评分数据时 level 为 nil，退回普通卡底。
                    StatusBannerView(
                        stress: todayScore?.stress,
                        readiness: todayScore?.readiness,
                        confidenceRaw: todayScore?.confidenceRaw,
                        onInfo: { showStressInfo = true },
                        // B2：主动作收窄到「状态大字 + 四段条 + 分数行」，ⓘ 不再被整块手势吞掉；
                        // VoiceOver 下主动作（Button）与 ⓘ 说明动作都可聚焦。
                        onTap: todayScore != nil ? { detailMode = .stress } : nil,
                        showsChevron: true,
                        style: .card
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    if todayMetrics == nil {
                        emptyState
                    } else {
                        VStack(spacing: 16) {
                            trendCard
                            adviceCard
                            sectionTitle("指标详情")
                            componentCards
                            completenessFootnote
                            groupCards
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 18)
                        .padding(.bottom, 24)
                    }
                }
            }
            // 顶部下拉刷新：iOS 标准原生 spinner，与「刷新健康数据」按钮走同一套逻辑。
            .withPullToRefresh {
                await pullToRefresh()
            }
            .background(AppScreenBackground(tone: .white))
            // H3：恢复系统导航栏（空标题），刷新 / 设置进 toolbar。
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        refreshAll()
                    } label: {
                        if isRefreshingAll {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .accessibilityLabel("刷新健康数据")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("设置")
                }
            }
            .sheet(isPresented: $showShare) {
                ShareCardView(score: todayScore, metrics: todayMetrics)
            }
            .sheet(isPresented: $showSettings) {
                // SettingsView 自带 NavigationStack，用 sheet 呈现避免导航栈嵌套。
                SettingsView()
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showIncompletePicker) {
                IncompleteSourcePickerView(
                    dayKey: todayScore?.dayKey ?? DayKey.key(for: .now),
                    autoMissing: incompleteSourcesDetected,
                    onChanged: recomputeScores
                )
                .presentationDragIndicator(.visible)
            }
            .task {
                await loadBriefingIfNeeded()
            }
            // O6：数据（指标 / 评分 / 喝水目标）变化时重算洞察行；纯计算放后台，body 只读缓存。
            .task(id: insightDataVersion) {
                await refreshInsightLine()
            }
            // 冷启动时当日评分 / 基线可能尚未落地：数据到位后再试一次自动生成，
            // 与 loadBriefingIfNeeded 中「未就绪不消耗令牌」配合，避免智能解读静默缺失。
            .onChange(of: todayScore?.dayKey) { _, _ in
                Task { await loadBriefingIfNeeded() }
            }
            .onChange(of: todayScore?.baselineDays) { _, _ in
                Task { await loadBriefingIfNeeded() }
            }
            .task {
                if currentSnapshot == nil {
                    refreshCurrentState()
                }
            }
            .sheet(isPresented: $showStressInfo) {
                StressSourceInfoView()
            }
            .sheet(item: $detailMode) { mode in
                DayDetailSheet(
                    mode: mode,
                    score: todayScore,
                    metrics: metrics,
                    intradaySummary: intradaySummary,
                    currentSnapshot: currentSnapshot,
                    isRefreshingCurrent: isRefreshingCurrent,
                    currentError: currentError,
                    currentUpdatedAt: currentUpdatedAt,
                    intradayError: intradayError,
                    onRefreshCurrent: refreshCurrentState
                )
            }
            .sheet(isPresented: $showBriefingDetail) {
                briefingDetail
            }
            .sensoryFeedback(.success, trigger: currentUpdatedAt)
            .sensoryFeedback(.warning, trigger: currentError != nil)
        }
    }

    // MARK: - 页头一行（H3）

    /// H3：沉浸头图退场后，页头收成「问候 + 日期」两行左对齐文字。
    /// 全语义档（AppType.cardTitle / small），无固定高度，Dynamic Type 全自动。
    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(greeting)
                .font(AppType.cardTitle)
            Text(dayText)
                .font(AppType.small)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// 问候语按当前时刻分段：`<11` 早上好、`<18` 下午好、否则晚上好
    /// （边界为约定值，产品口径变化时只调这两个数）。
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        if hour < 11 { return "早上好" }
        if hour < 18 { return "下午好" }
        return "晚上好"
    }

    /// 「M月d日 星期X」：沿用系统 Date.FormatStyle（与其他页面的 date.formatted 习惯一致）。
    private var dayText: String {
        Date.now.formatted(.dateTime.month().day().weekday(.wide))
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "heart.slash")
                .font(.system(size: 30))
                .foregroundStyle(AppPalette.ink4)
            Text("还没有健康数据")
                .font(.headline)
            Text("去「设置 → 数据管理」载入示例数据，或授权 HealthKit 后下拉刷新。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("去设置") { showSettings = true }
                    .buttonStyle(.borderedProminent)
                Button("刷新") { refreshAll() }
                    .buttonStyle(.bordered)
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .appCard(padding: 24)
        .padding(.horizontal, 16)
        .padding(.top, 24)
    }

    // MARK: - 核心概览卡

    /// 核心曲线卡：只放 HRV / 压力两条近 7 天曲线，整块可点进「此刻与日内」。
    private var trendCard: some View {
        HStack(alignment: .top, spacing: 14) {
            trendMetric(
                title: "HRV 曲线",
                value: hrvToday,
                unit: "ms",
                noteText: hrvNoteText,
                noteSymbol: hrvNoteSymbol,
                noteTint: hrvNoteTint,
                values: recentHRVValues,
                tint: AppPalette.teal,
                mode: .hrv
            )
            Divider().frame(height: 112)
            trendMetric(
                title: "压力曲线",
                value: stressToday,
                unit: "分",
                noteText: stressNoteText,
                noteSymbol: stressNoteSymbol,
                noteTint: stressNoteTint,
                values: recentStressValues,
                tint: stressTint,
                mode: .stress
            )
        }
        .appCard()
        .cardScrollEffect()
    }

    /// 建议 + 解读卡：与曲线分开成独立卡片，不再和图表连在一起。
    private var adviceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            adviceRow
            insightRow
            intakeStatusRow
            summaryBody
            Text(updateText)
                .font(.caption2)
                .foregroundStyle(.tertiary)
            Divider()
            summaryFooter
        }
        .appCard()
        .cardScrollEffect()
    }

    /// 生效的喝水目标（毫升）与咖啡因上限（毫克），与 ActionDetailView 同口径钳制。
    private var waterTargetMl: Double {
        IntakeGoal.clamp(storedWaterTargetMl, in: IntakeGoal.waterRange)
    }
    private var caffeineLimitMg: Double {
        IntakeGoal.clamp(storedCaffeineLimitMg, in: IntakeGoal.caffeineRange)
    }

    /// O4 保守版：饮水 / 咖啡因的维护仍只在「行动」页（本页既有决策不推翻），
    /// 这里在建议卡内露出一条当日只读状态，点按切到行动标签去打卡。
    /// 当日既没有饮水也没有咖啡因数据时整行隐藏，不显示 0/0。
    @ViewBuilder
    private var intakeStatusRow: some View {
        if let statusText = intakeStatusText {
            Button {
                tabState.selection = .actions
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "drop.fill")
                        .font(AppType.tiny.weight(.bold))
                        .foregroundStyle(AppPalette.water)
                    Text(statusText)
                        .font(AppType.small.monospacedDigit())
                        .foregroundStyle(AppPalette.ink2)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(AppType.tiny.weight(.semibold))
                        .foregroundStyle(AppPalette.ink4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: AppTheme.radius12, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("今日\(statusText)。轻点前往行动页记录饮水和咖啡因")
        }
    }

    /// 状态行文案：只拼当日有数据的部分（水 / 咖啡因各自独立判断），
    /// 形如「今日 饮水 850/1500 毫升 · 咖啡因 120/400 毫克」；全无数据返回 nil。
    private var intakeStatusText: String? {
        var parts: [String] = []
        if let water = todayMetrics?.waterTotalMl {
            parts.append("饮水 \(Int(water.rounded()))/\(Int(waterTargetMl.rounded())) 毫升")
        }
        if let caffeine = todayMetrics?.dietaryCaffeineMg {
            parts.append("咖啡因 \(Int(caffeine.rounded()))/\(Int(caffeineLimitMg.rounded())) 毫克")
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    // MARK: - O6 洞察建议行

    /// 数据版本：指标 / 评分 / 喝水目标任一变化才重算洞察行（与洞察页的失效思路一致）。
    private var insightDataVersion: String {
        [
            "\(metrics.count)",
            metrics.first?.dayKey ?? "",
            "\(scores.count)",
            "\(scores.first?.computedAt.timeIntervalSince1970 ?? 0)",
            "\(waterTargetMl)",
            "\(caffeineLimitMg)",
        ].joined(separator: "|")
    }

    /// 与洞察页同口径的后台重算：近 30 天指标 + 评分 → ActionImpactEngine.evaluate → 取第一条结论。
    /// 不新增任何统计算法；饮水 / 咖啡因用 DailyMetrics 的合并总量（waterTotalMl / dietaryCaffeineMg），
    /// 与行动页、评分层一致。
    @MainActor
    private func refreshInsightLine() async {
        let cutoff = DayKey.addingDays(-29, to: DayKey.startOfDay(.now))
        var scoreByKey: [String: Double] = [:]
        for score in scores {
            if let stress = score.stress {
                scoreByKey[score.dayKey] = stress
            }
        }
        let actionDays: [ActionDay] = metrics
            .filter { $0.date >= cutoff }
            .sorted { $0.date < $1.date }
            .compactMap { metric in
                guard let stress = scoreByKey[metric.dayKey] else { return nil }
                var manual: [String: Double] = [:]
                if let water = metric.waterTotalMl {
                    manual["water"] = water
                }
                if let caffeine = metric.dietaryCaffeineMg {
                    manual["caffeine"] = caffeine
                }
                return ActionDay(date: metric.date, stress: stress, snapshot: metric.snapshot, manual: manual)
            }
        let waterTargetMl = self.waterTargetMl
        let caffeineLimitMg = self.caffeineLimitMg
        let summary = await Task.detached(priority: .utility) {
            ActionImpactEngine.evaluate(
                days: actionDays,
                waterTargetMl: waterTargetMl,
                caffeineLimitMg: caffeineLimitMg
            )
        }.value
        insightLine = AdviceInsight.line(
            from: summary,
            waterTargetMl: waterTargetMl,
            caffeineLimitMg: caffeineLimitMg
        )
    }

    /// 洞察行：文案来自 AdviceInsight（只复用引擎已算出的结论），点按切到行动页查看完整洞察。
    /// 无结论时整行隐藏（不硬造建议）。
    @ViewBuilder
    private var insightRow: some View {
        if let line = insightLine {
            Button {
                tabState.selection = .actions
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: line.isPositive ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis")
                        .font(AppType.tiny.weight(.bold))
                        .foregroundStyle(line.isPositive ? AppPalette.teal : AppPalette.orange)
                        .frame(width: 22, height: 22)
                        .background(Color(.secondarySystemGroupedBackground), in: Circle())
                    Text(line.text)
                        .font(AppType.small)
                        .foregroundStyle(AppPalette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(AppType.tiny.weight(.semibold))
                        .foregroundStyle(AppPalette.ink4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: AppTheme.radius12, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(line.text)轻点前往行动页查看洞察详情")
        }
    }

    private func trendMetric(
        title: String,
        value: Double?,
        unit: String,
        noteText: String,
        noteSymbol: String?,
        noteTint: Color,
        values: [Double],
        tint: Color,
        mode: DayDetailMode
    ) -> some View {
        Button {
            detailMode = mode
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(AppType.tiny.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value.map { "\(Int($0.rounded()))" } ?? "—")
                        .font(.system(size: trendMetricSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(value == nil ? Color.secondary : Color.primary)
                        .contentTransition(.numericText())
                    Text(unit)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 3) {
                    if let noteSymbol {
                        Image(systemName: noteSymbol)
                            .font(AppType.tiny.weight(.bold))
                            .foregroundStyle(noteTint)
                    }
                    Text(noteText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                trendChart(values: values, tint: tint)
                    .frame(height: 48)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("轻点查看此刻与日内")
    }

    /// 近 7 天曲线：面积渐变 + 折线 + 最新点，不画坐标轴。
    private func trendChart(values: [Double], tint: Color) -> some View {
        Chart {
            ForEach(values.indices, id: \.self) { index in
                AreaMark(
                    x: .value("天", index),
                    y: .value("值", values[index])
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [tint.opacity(0.24), tint.opacity(0.01)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                LineMark(
                    x: .value("天", index),
                    y: .value("值", values[index])
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
            if let last = values.indices.last {
                PointMark(
                    x: .value("天", last),
                    y: .value("值", values[last])
                )
                .foregroundStyle(tint)
                .symbolSize(22)
            }
        }
        .chartYScale(domain: sparkDomain(values))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .frame(maxWidth: .infinity)
        .opacity(values.count > 1 ? 1 : 0)
        .accessibilityHidden(true)
    }

    private func sparkDomain(_ values: [Double]) -> ClosedRange<Double> {
        guard let min = values.min(), let max = values.max() else { return 0...1 }
        let padding = Swift.max((max - min) * 0.25, 1)
        return (min - padding)...(max + padding)
    }

    private var adviceRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AppPalette.greenDeep)
                .frame(width: 22, height: 22)
                .background(Color(.secondarySystemGroupedBackground), in: Circle())
            Text(adviceText)
                .font(.footnote)
                .foregroundStyle(AppPalette.ink2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            AppPalette.greenSoft,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    private var adviceText: String {
        guard let stress = todayScore?.stress else {
            return "继续佩戴手表，积累更多数据后给出更贴合你的建议。"
        }
        switch StressEngine.level(for: stress, config: ScoringConfig()) {
        case .low:
            return "状态不错，试试接触一点自然光、活动几分钟，让身体保持良好的节奏。"
        case .moderateLow:
            return "整体平稳，注意适时起身活动，减少长时间静坐带来的疲劳。"
        case .elevated:
            return "压力略高，试着放慢节奏、做几组深呼吸，给身体留出恢复时间。"
        case .high:
            return "压力偏高，建议尽快休息，减少高强度安排，优先保证睡眠。"
        }
    }

    /// AI 解读：有缓存就展示摘要，没有时按配置 / 基线状态给出对应入口。
    @ViewBuilder
    private var summaryBody: some View {
        if isGeneratingBriefing {
            HStack(spacing: 8) {
                ProgressView()
                Text("正在生成解读…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else if let briefingError {
            VStack(alignment: .leading, spacing: 6) {
                Text(briefingError)
                    .font(.footnote)
                    .foregroundStyle(.red)
                Button("重试") {
                    generateBriefing(force: true)
                }
                .font(.footnote.weight(.medium))
            }
        } else if let report = cachedBriefing {
            Text(report.summary)
                .font(.footnote)
                .foregroundStyle(AppPalette.ink2)
                .lineLimit(4)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if !BriefingService.isConfigured() {
            Text("还没有配置 AI 服务，可在「设置 → AI 服务」填入 API Key 后生成解读。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if let score = todayScore, score.baselineDays < 3 {
            Text("个人基线还在积累，至少 3 天后可生成 AI 解读。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Button {
                generateBriefing(force: false)
            } label: {
                Label("生成智能评分", systemImage: "sparkles")
                    .font(.footnote.weight(.medium))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
    }

    private var summaryFooter: some View {
        HStack(spacing: 0) {
            Button {
                showBriefingDetail = true
            } label: {
                Text("详细解读")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            Divider().frame(height: 16)
            NavigationLink {
                ChatView(dayKey: todayKey)
            } label: {
                Text("问问 AI")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            // B3：分享入口从页头悬浮按钮移到建议卡，成为第三段；沿用现有 showShare sheet。
            // 无评分数据时隐藏（分享对象是今日评分卡，没有分数就没有可分享的内容）。
            if todayScore != nil {
                Divider().frame(height: 16)
                Button {
                    showShare = true
                } label: {
                    Text("分享")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("分享今日评分")
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(AppPalette.greenDeep)
        .padding(.top, 2)
    }

    private var updateText: String {
        let date = todayReportRow?.generatedAt ?? todayMetrics?.updatedAt
        guard let date else { return "数据尚未更新" }
        return "数据更新于 \(date.formatted(date: .omitted, time: .shortened))"
    }

    // MARK: - 核心指标数据

    private var stressToday: Double? {
        todayScore?.stress
    }

    private var hrvToday: Double? {
        todayMetrics?.hrvSDNN ?? todayMetrics?.hrvLatest
    }

    /// 近 7 天（含今天）的压力值与日均 HRV，用于列平均与曲线。
    private var recentStressValues: [Double] {
        Array(scores.prefix(7).reversed()).compactMap(\.stress)
    }

    private var recentHRVValues: [Double] {
        Array(metrics.prefix(7).reversed()).compactMap { $0.hrvSDNN ?? $0.hrvLatest }
    }

    private var stressTint: Color {
        TodayStatusPresentation.make(stress: stressToday).level?.tint ?? AppPalette.orange
    }

    private func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private var stressNoteText: String {
        guard let avg = average(recentStressValues) else { return "7 天暂无数据" }
        return "7 天均值 \(Int(avg.rounded())) 分"
    }

    private var stressNoteSymbol: String? {
        guard let avg = average(recentStressValues), let today = stressToday else { return nil }
        // 压力越低越好，方向与 HRV 相反。
        if today < avg - 1 { return "arrow.down" }
        if today > avg + 1 { return "arrow.up" }
        return "arrow.right"
    }

    private var stressNoteTint: Color {
        guard let avg = average(recentStressValues), let today = stressToday else { return .secondary }
        if today < avg - 1 { return AppPalette.greenDeep }
        if today > avg + 1 { return AppPalette.orange }
        return .secondary
    }

    private var hrvNoteText: String {
        guard let avg = average(recentHRVValues) else { return "7 天暂无数据" }
        return "7 天均值 \(Int(avg.rounded()))ms"
    }

    private var hrvNoteSymbol: String? {
        guard let avg = average(recentHRVValues), let today = hrvToday else { return nil }
        if today > avg + 1 { return "arrow.up" }
        if today < avg - 1 { return "arrow.down" }
        return "arrow.right"
    }

    private var hrvNoteTint: Color {
        guard let avg = average(recentHRVValues), let today = hrvToday else { return .secondary }
        if today > avg + 1 { return AppPalette.greenDeep }
        if today < avg - 1 { return AppPalette.orange }
        return .secondary
    }

    // MARK: - 页面结构

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppPalette.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .padding(.top, 4)
    }

    @ViewBuilder
    private var componentCards: some View {
        if let metrics = todayMetrics, let score = todayScore {
            let readiness = decodeReadiness(score)
            let skipped = decodeSkipped(score)
            let sleepGroup = MetricGroup(
                title: "睡眠",
                icon: "moon.zzz.fill",
                tint: .indigo,
                rows: SleepCardView.detailRows(
                    metrics,
                    recentRestingHR: self.metrics.dropFirst().map(\.restingHR)
                ),
                footnote: "恢复性分为展示指标，不参与状态 / 压力评分；夜间心率下降以近 3 天平均静息心率为基线。"
            )
            let autonomicGroup = MetricGroup(
                title: "心率变异性 / 静息心率",
                icon: "waveform.path.ecg",
                tint: .pink,
                rows: autonomicRows(metrics),
                footnote: "HRV 与静息心率均相对 28 天个人基线评估，数值缺失时沿用最近一次读数。"
            )
            let activityGroup = MetricGroup(
                title: "活动",
                icon: "figure.walk",
                tint: .green,
                rows: activityRows(metrics),
                footnote: "活动负荷取近 7 天与近 28 天均值之比，数据来自健康 App。"
            )
            let vitalsGroup = MetricGroup(
                title: "生命体征",
                icon: "thermometer.medium",
                tint: .teal,
                rows: vitalRows(metrics),
                footnote: "血压 / 血糖没有设备时，可在健康 App 手动记录；异常值仅作提示，非医疗诊断。"
            )
            VStack(spacing: 12) {
                metricCardLink(group: sleepGroup, score: readiness?.sleep) {
                    SleepCardView(
                        metrics: metrics,
                        componentScore: readiness?.sleep,
                        showsDetail: true,
                        skipLabel: skipLabel(
                            for: [.sleep], skipped: skipped, hasScore: readiness?.sleep != nil
                        ),
                        recentRestingHR: self.metrics.dropFirst().map(\.restingHR)
                    )
                }
                metricCardLink(group: autonomicGroup, score: readiness?.autonomic) {
                    ComponentCard(
                        title: autonomicGroup.title,
                        icon: autonomicGroup.icon,
                        tint: autonomicGroup.tint,
                        score: readiness?.autonomic,
                        rows: autonomicGroup.rows,
                        footnote: autonomicGroup.footnote,
                        showsDetail: true,
                        skipLabel: skipLabel(
                            for: [.hrv, .restingHR],
                            skipped: skipped,
                            hasScore: readiness?.autonomic != nil
                        )
                    )
                }
                metricCardLink(group: activityGroup, score: readiness?.load) {
                    ComponentCard(
                        title: activityGroup.title,
                        icon: activityGroup.icon,
                        tint: activityGroup.tint,
                        score: readiness?.load,
                        rows: activityGroup.rows,
                        footnote: activityGroup.footnote,
                        showsDetail: true,
                        skipLabel: skipLabel(
                            for: [.activity], skipped: skipped, hasScore: readiness?.load != nil
                        )
                    )
                }
                metricCardLink(group: vitalsGroup, score: readiness?.vitals) {
                    ComponentCard(
                        title: vitalsGroup.title,
                        icon: vitalsGroup.icon,
                        tint: vitalsGroup.tint,
                        score: readiness?.vitals,
                        rows: vitalsGroup.rows,
                        footnote: vitalsGroup.footnote,
                        showsDetail: true,
                        skipLabel: skipLabel(
                            for: [.vitals], skipped: skipped, hasScore: readiness?.vitals != nil
                        )
                    )
                }
            }
        }
    }

    /// 「指标详情」区共用的整卡跳转：点卡片 push 到指标分组详情页。
    /// 卡片内部不再放 NavigationLink，避免嵌套导航链接抢手势。
    private func metricCardLink<Card: View>(
        group: MetricGroup,
        score: Double?,
        @ViewBuilder card: () -> Card
    ) -> some View {
        NavigationLink {
            MetricGroupDetailView(group: group, score: score, metrics: self.metrics)
        } label: {
            card()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }

    /// 数据源完整度并入拆解区脚注，不再单独占一张卡片。
    @ViewBuilder
    private var completenessFootnote: some View {
        if let score = todayScore {
            let skipped = decodeSkipped(score)
            VStack(alignment: .leading, spacing: 4) {
                Text(dataCoverageText(score))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // 明确标识被跳过的评分项及其原因（数据不全 / 手动标记）。
                if !skipped.isEmpty {
                    Text("已跳过：" + skipped.map(\.displayText).joined(separator: "、"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if score.confidenceRaw == ScoreConfidence.insufficient.rawValue {
                    Text("正在积累个人基线：已有 \(score.baselineDays) 天，还需约 \(max(0, 7 - score.baselineDays)) 天才能稳定评分。")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Button {
                    showIncompletePicker = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.badge.questionmark")
                        Text("标记数据不全")
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            .padding(.horizontal, 4)
        }
    }

    private func dataCoverageText(_ score: DailyScore) -> String {
        var text = "\(score.completeness)/\(MetricSource.allCases.count) 数据源可用 · 基线 \(score.baselineDays) 天"
        if !score.missing.isEmpty {
            text += " · 缺失：\(score.missing)"
        }
        return text
    }

    @ViewBuilder
    private var groupCards: some View {
        // 饮食与饮水只在「行动」页维护，首页指标详情不再重复展示。
        let groups = MetricGroupFactory.groups(metrics: metrics)
            .filter { $0.title != "饮食与饮水" }
        if groups.isEmpty {
            Text("指标详情暂无更多数据。体重来自智能秤，血压 / 血糖需要在健康 App 或设备中记录。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .appCard(padding: 14)
        } else {
            let readiness = todayScore.flatMap(decodeReadiness)
            let skipped = todayScore.map(decodeSkipped) ?? []
            VStack(spacing: 12) {
                ForEach(groups, id: \.title) { group in
                    let score = groupScore(title: group.title, components: readiness)
                    metricCardLink(group: group, score: score) {
                        MetricGroupCard(
                            title: group.title,
                            icon: group.icon,
                            tint: group.tint,
                            rows: group.rows,
                            footnote: group.footnote,
                            score: score,
                            showsDetail: true,
                            skipLabel: skipLabel(
                                for: groupSources(for: group.title),
                                skipped: skipped,
                                hasScore: score != nil
                            )
                        )
                    }
                }
            }
        }
    }

    /// 分组卡与评分引擎的分项对应关系：心肺体能 → fitnessBody，生活节律 → circadian，
    /// 饮食与饮水 → nutrition，身体成分 → bodyComposition（仅展示，不并入综合评分）。
    /// 数据不足时引擎会给 nil，对应分组就不显示评分角标。
    private func groupScore(title: String, components: ReadinessComponents?) -> Double? {
        switch title {
        case "心肺体能": return components?.fitnessBody
        case "生活节律": return components?.circadian
        case "饮食与饮水": return components?.nutrition
        case "身体成分": return components?.bodyComposition
        default: return nil
        }
    }

    // MARK: - 数据刷新

    /// 首页刷新按钮：先刷新此刻 / 日内信号，再拉一次健康数据并重算评分。
    private func refreshAll() {
        guard !isRefreshingAll else { return }
        isRefreshingAll = true
        Task { @MainActor in
            let perfToken = PerformanceTrace.shared.begin("页面 · 今日 · 全部刷新", category: .page)
            defer { PerformanceTrace.shared.end(perfToken) }
            await appModel.pullToRefresh { await pullToRefresh() }
            isRefreshingAll = false
        }
    }

    /// 顶部下拉刷新与刷新按钮共用的实际动作：此刻 / 日内信号 + 健康数据同步。
    private func pullToRefresh() async {
        await refreshCurrentStateNow()
        await appModel.sync()
        if case let .failed(message) = appModel.phase {
            currentError = message
        }
    }

    private func refreshCurrentState() {
        Task { await refreshCurrentStateNow() }
    }

    private func refreshCurrentStateNow() async {
        guard !isRefreshingCurrent else { return }
        let perfToken = PerformanceTrace.shared.begin("页面 · 今日 · 刷新此刻状态", category: .page)
        defer { PerformanceTrace.shared.end(perfToken) }
        isRefreshingCurrent = true
        currentError = nil
        intradayError = nil

        let todaySnapshot = todayMetrics?.snapshot ?? DailySnapshot(dayKey: todayKey, date: .now)
        let history = metrics.dropFirst().map(\.snapshot)
        let service = HealthKitService()

        // 先把两路信号都取回、算好，最后一次性提交状态。
        // 之前每个 do 块各带一个 withAnimation(.snappy)，松手后连续触发两次
        // 整棵首页树（含 Charts）动画重绘，是「卡两下」的根因；合并为一次事务。
        var nextSnapshot: CurrentStateSnapshot?
        var nextIntraday: IntradaySummary?
        var nextUpdatedAt: Date?
        var nextCurrentError: String?
        var nextIntradayError: String?

        do {
            let signals = try await service.fetchCurrentSignals()
            nextSnapshot = CurrentStateEngine.evaluate(
                today: todaySnapshot,
                history: history,
                readiness: todayScore?.readiness,
                signals: signals
            )
            nextUpdatedAt = .now
        } catch {
            nextCurrentError = error.localizedDescription
        }

        do {
            let signals = try await service.fetchIntradaySignals()
            nextIntraday = IntradayStressEngine.evaluate(
                today: todaySnapshot,
                history: history,
                signals: signals
            )
        } catch {
            nextIntradayError = error.localizedDescription
        }

        let transaction = Transaction(animation: reduceMotion ? nil : .snappy)
        withTransaction(transaction) {
            if let nextSnapshot { currentSnapshot = nextSnapshot }
            if let nextUpdatedAt { currentUpdatedAt = nextUpdatedAt }
            if let nextIntraday { intradaySummary = nextIntraday }
            currentError = nextCurrentError
            intradayError = nextIntradayError
            isRefreshingCurrent = false
        }
    }

    // MARK: - 晨报生成

    private var todayKey: String {
        DayKey.key(for: .now)
    }

    /// 当天报告行，不按状态过滤。
    /// `BriefingService.generate(force: true)` 会先把同一行改成 pending，
    /// 但 payloadJSON 仍保留上一次成功内容；只认 status == .success 会让
    /// 详情页在点击「重新生成」的瞬间变成空白 sheet（白屏）。
    private var todayReportRow: DailyReport? {
        reports.first { $0.dayKey == todayKey }
    }

    private var cachedBriefing: BriefingReport? {
        guard let json = todayReportRow?.payloadJSON?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(BriefingReport.self, from: json)
    }

    private func loadBriefingIfNeeded() async {
        guard !didAttemptAutoGenerate else { return }
        if let existing = todayReportRow {
            switch existing.status {
            case .success:
                if cachedBriefing == nil {
                    briefingError = "已保存的评分报告无法读取，请重新生成。"
                }
            case .failed:
                briefingError = existing.errorMessage ?? "上次生成失败，请手动重试。"
            case .pending:
                briefingError = "上次生成没有完成（可能被中断），点击重试。"
            }
            // 已有当日报告行：无需自动生成，标记避免每次进页面重复判定。
            didAttemptAutoGenerate = true
            return
        }
        // 数据未就绪（无当日评分、基线不足、AI 未配置）时不消耗令牌，
        // 待同步落地后由刷新触发的 loadBriefingIfNeeded 再试，避免本次会话永不生成。
        guard BriefingService.isConfigured(),
              let score = todayScore,
              score.baselineDays >= 3
        else { return }
        // 只有真正要发起生成时才置位，防止 guard 提前 return 后令牌被白白消耗。
        didAttemptAutoGenerate = true
        generateBriefing(force: false)
    }

    private func generateBriefing(force: Bool) {
        guard !isGeneratingBriefing else { return }
        guard AISmartScoringSettings.isEnabled else {
            briefingError = "已在设置中关闭「智能评分」AI 功能。"
            return
        }
        isGeneratingBriefing = true
        briefingError = nil
        Task { @MainActor in
            let perfToken = PerformanceTrace.shared.begin("页面 · 今日 · 生成晨报", category: .page)
            defer { PerformanceTrace.shared.end(perfToken) }
            do {
                let service = BriefingService(context: context)
                _ = try await service.generate(dayKey: todayKey, force: force)
            } catch {
                briefingError = error.localizedDescription
            }
            isGeneratingBriefing = false
        }
    }

    @ViewBuilder
    private var briefingDetail: some View {
        if let report = cachedBriefing {
            BriefingDetailSheet(
                report: report,
                readiness: todayScore?.readiness,
                stress: todayScore?.stress,
                baselineDays: todayScore?.baselineDays ?? 0,
                updatedAt: todayReportRow?.generatedAt,
                isGenerating: isGeneratingBriefing,
                errorMessage: briefingError,
                onRegenerate: { generateBriefing(force: true) }
            )
        } else {
            briefingPlaceholder
        }
    }

    /// sheet 的兜底内容：首次生成、生成中、生成失败且没有历史报告时都有可见界面，
    /// 绝不给 EmptyView，否则用户只会看到一片白。
    private var briefingPlaceholder: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if isGeneratingBriefing {
                    ProgressView()
                    Text("正在生成智能评分…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: briefingError == nil ? "sparkles" : "exclamationmark.triangle")
                        .font(.system(size: 30))
                        .foregroundStyle(briefingError == nil ? .orange : .red)
                    Text(briefingError ?? "暂时还没有可显示的智能评分。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("重新生成") {
                        generateBriefing(force: true)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppScreenBackground(tone: .lavender))
            .navigationTitle("智能评分")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showBriefingDetail = false }
                }
            }
        }
    }

    // MARK: - 展示辅助

    private func decodeReadiness(_ score: DailyScore) -> ReadinessComponents? {
        guard let json = score.readinessComponentsJSON?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ReadinessComponents.self, from: json)
    }

    /// 解码当天被跳过的评分项；旧数据 skippedJSON 为 nil 时按空数组处理。
    private func decodeSkipped(_ score: DailyScore) -> [SourceSkip] {
        guard let json = score.skippedJSON?.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([SourceSkip].self, from: json)) ?? []
    }

    /// 卡片角标：评分缺失且相关数据源被跳过时显示「已跳过」，明确标识该项未参与评分。
    private func skipLabel(
        for sources: Set<MetricSource>,
        skipped: [SourceSkip],
        hasScore: Bool
    ) -> String? {
        guard !hasScore else { return nil }
        return skipped.contains { sources.contains($0.source) } ? "已跳过" : nil
    }

    /// 更多指标分组卡对应的数据源；用于映射跳过状态到卡片角标。
    private func groupSources(for title: String) -> Set<MetricSource> {
        switch title {
        case "心肺体能", "身体成分": return [.fitnessBody]
        case "生活节律": return [.circadian]
        case "饮食与饮水": return [.nutrition]
        default: return []
        }
    }

    private func autonomicRows(_ metrics: DailyMetrics) -> [InfoRow] {
        var rows: [InfoRow] = []
        if let hrv = metrics.hrvLatest ?? metrics.hrvSDNN {
            var value = "\(Int(hrv.rounded())) ms"
            if let measuredAt = metrics.hrvLatestAt {
                value += " · \(measuredAt.formatted(.relative(presentation: .named)))"
            }
            rows.append(InfoRow(label: "HRV", value: value))
        } else {
            rows.append(InfoRow(label: "HRV", value: "—"))
        }
        rows.append(InfoRow(label: "静息心率", value: metrics.restingHR.map { "\(Int($0.rounded())) 次/分" } ?? "—"))
        return rows
    }

    private func activityRows(_ metrics: DailyMetrics) -> [InfoRow] {
        [
            InfoRow(label: "步数", value: metrics.steps.map { "\(Int($0.rounded()))" } ?? "—"),
            InfoRow(label: "活动能量", value: metrics.activeEnergy.map { "\(Int($0.rounded())) 千卡" } ?? "—"),
            InfoRow(label: "锻炼", value: metrics.exerciseMinutes.map { "\(Int($0.rounded())) 分钟" } ?? "—"),
        ]
    }

    private func vitalRows(_ metrics: DailyMetrics) -> [InfoRow] {
        var rows: [InfoRow] = [
            InfoRow(label: "呼吸频率", value: metrics.respiratoryRate.map { String(format: "%.1f 次/分", $0) } ?? "—"),
            InfoRow(label: "血氧", value: metrics.spo2.map { String(format: "%.0f%%", $0) } ?? "—"),
        ]
        if let wrist = latestWristTemperature() {
            rows.append(InfoRow(label: "手腕温度", value: wrist))
        } else {
            rows.append(InfoRow(label: "手腕温度", value: "—"))
        }
        return rows
    }

    private func latestWristTemperature() -> String? {
        guard let latest = metrics.first(where: { $0.wristTempC != nil }),
              let temperature = latest.wristTempC
        else { return nil }
        let suffix = latest.dayKey == todayKey
            ? ""
            : " · \(latest.date.formatted(.dateTime.month().day()))"
        return String(format: "%.1f℃%@", temperature, suffix)
    }
}

struct ConfidenceBadge: View {
    let raw: String

    private var text: String {
        switch raw {
        case ScoreConfidence.full.rawValue: return "数据完整"
        case ScoreConfidence.low.rawValue: return "低置信度"
        default: return "基线积累中"
        }
    }

    private var tint: Color {
        switch raw {
        case ScoreConfidence.full.rawValue: return .green
        case ScoreConfidence.low.rawValue: return .orange
        default: return .gray
        }
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(0.12), in: Capsule())
            .foregroundStyle(tint)
    }
}

#Preview {
    let container = try! ModelContainer(
        for: DailyMetrics.self, DailyScore.self, DailyReport.self, ChatSession.self, ActionCheckIn.self, MoodEntry.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    return TodayView()
        .environment(AppModel(context: container.mainContext))
        .modelContainer(container)
}
