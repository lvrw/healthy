import AppIntents
import SwiftUI
import WidgetKit

// MARK: - 数据

/// 时间线 entry：snapshot 为 nil 表示主 App 从未写入过（从未打开过 App）。
struct WaterSnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetWaterData.Snapshot?
}

struct WaterSnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterSnapshotEntry {
        WaterSnapshotEntry(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WaterSnapshotEntry) -> Void) {
        completion(WaterSnapshotEntry(date: .now, snapshot: WidgetWaterData.readSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterSnapshotEntry>) -> Void) {
        // 数据由主 App 在每次合并后写入并主动 reload 时间线；
        // 这里只放当前值（policy .never），不自行预测未来进度，避免展示过期假数据。
        completion(Timeline(
            entries: [WaterSnapshotEntry(date: .now, snapshot: WidgetWaterData.readSnapshot())],
            policy: .never
        ))
    }
}

// MARK: - 打卡意图

/// 小组件「+250ml」按钮：只往 App Group 的待处理队列排队（与手表侧 WaterShared 同一语义），
/// 由主 App 在下次启动 / 回前台时落库并写回健康 App。
/// identifier 直接用作 ActionCheckIn.syncID，主 App 按 syncID 幂等去重，重复消费不双计。
struct LogWidgetWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "记录 250 毫升饮水"
    static let description = IntentDescription("在小组件上记录一杯水，打开 App 后自动并入今日饮水。")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard WidgetWaterData.enqueuePending(amountMl: WidgetWaterData.defaultCupMl) != nil else {
            return .result(dialog: "暂时无法记录，请打开 App 后重试")
        }
        return .result(dialog: "已记录 \(Int(WidgetWaterData.defaultCupMl))ml，打开 App 后并入今日饮水")
    }
}

// MARK: - 视图

struct WaterWidgetEntryView: View {
    let entry: WaterSnapshotEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, snapshot.targetMl > 0 {
                if family == .systemMedium {
                    WaterWidgetMediumContent(snapshot: snapshot)
                } else {
                    WaterWidgetSmallContent(snapshot: snapshot)
                }
            } else {
                WaterWidgetPlaceholder()
            }
        }
        // iOS 17+ 小组件必须声明 containerBackground，否则在桌面显示异常。
        .containerBackground(for: .widget) {
            Color(.systemBackground)
        }
    }
}

/// 进度区共用的头部。
private struct WaterWidgetHeader: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "drop.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.blue)
            Text("今日饮水")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// systemSmall：紧凑竖排——数值 / 进度条 / 一键打卡。
private struct WaterWidgetSmallContent: View {
    let snapshot: WidgetWaterData.Snapshot

    var body: some View {
        // 目标已写入但当天还没有饮水数据时按 0 / 目标展示（目标有效，不算「0/0」占位）。
        let todayMl = snapshot.todayMl ?? 0
        let ratio = min(max(todayMl / snapshot.targetMl, 0), 1)
        VStack(alignment: .leading, spacing: 8) {
            WaterWidgetHeader()
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(Int(todayMl.rounded()))")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("/ \(Int(snapshot.targetMl.rounded())) ml")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            ProgressView(value: ratio)
                .tint(.blue)
            Button(intent: LogWidgetWaterIntent()) {
                Label("+\(Int(WidgetWaterData.defaultCupMl))ml", systemImage: "plus")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// systemMedium：左侧进度信息，右侧大按钮，留白更从容。
private struct WaterWidgetMediumContent: View {
    let snapshot: WidgetWaterData.Snapshot

    var body: some View {
        let todayMl = snapshot.todayMl ?? 0
        let ratio = min(max(todayMl / snapshot.targetMl, 0), 1)
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                WaterWidgetHeader()
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(Int(todayMl.rounded()))")
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .monospacedDigit()
                    Text("/ \(Int(snapshot.targetMl.rounded())) ml")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: ratio)
                    .tint(.blue)
            }
            Spacer(minLength: 0)
            Button(intent: LogWidgetWaterIntent()) {
                Label("+\(Int(WidgetWaterData.defaultCupMl))ml", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
        }
    }
}

/// 主 App 从未写入过快照：显示占位文案，不显示 0/0；按钮仍然可用。
private struct WaterWidgetPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WaterWidgetHeader()
            Spacer()
            Text("打开 App 同步后\n显示今日饮水进度")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            Button(intent: LogWidgetWaterIntent()) {
                Label("+\(Int(WidgetWaterData.defaultCupMl))ml", systemImage: "plus")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HealthyWaterWidget", provider: WaterSnapshotProvider()) { entry in
            WaterWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("今日饮水")
        .description("查看今日饮水进度，一键记录 250 毫升。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
