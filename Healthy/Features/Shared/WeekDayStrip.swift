import SwiftUI

/// 统一「选一天」周历条（C2）：行动页顶部与饮食 / 健身 / 行动详情页共用同一套视觉。
/// 以原 ActionView.dateSwitcher 为准——
/// 选中 = tint.opacity(0.14) 填充 + R12（不描边，遵守「阴影与描边二选一」）；
/// 今日 = tint 色字（不带填充）；周一 → 周日固定首日；
/// 日历图标 / 「回到今天」为行动页可选，左右箭头翻周保留给详情页。
struct WeekDayStrip: View {
    @Binding var selectedDate: Date
    /// 非 nil 时右侧显示日历图标，点按置 true（行动页据此弹日期选择层）。
    var showsDatePicker: Binding<Bool>? = nil
    var tint: Color = AppPalette.greenDeep
    /// 详情页样式：左右箭头翻整周，最右不超过今天所在周。
    var showsWeekArrows: Bool = false
    /// 行动页样式：周历下方显示「M月d日 EEE + 回到今天」行。
    var showsDateLabel: Bool = false

    private var calendar: Calendar { .current }
    private var today: Date { DayKey.startOfDay(.now) }
    private var key: String { DayKey.key(for: selectedDate) }

    /// 选中日期所在周（周一 → 周日，固定以周一为首日）。
    private var weekDates: [Date] {
        let weekday = calendar.component(.weekday, from: selectedDate)
        // Gregorian weekday：1=周日、2=周一…7=周六；先回退到本周周一。
        let offsetToMonday = (weekday + 5) % 7
        let monday = DayKey.addingDays(-offsetToMonday, to: DayKey.startOfDay(selectedDate))
        return (0..<7).map { DayKey.addingDays($0, to: monday) }
    }

    /// 当前周是否已含今天：含今天时不能再往后翻。
    private var isCurrentWeek: Bool {
        weekDates.contains { $0 >= today }
    }

    private var isToday: Bool { key == DayKey.key(for: today) }

    private static let dateLabelFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEE"
        return formatter
    }()

    private func weekdayLabel(for date: Date) -> String {
        if DayKey.key(for: date) == DayKey.key(for: today) { return "今" }
        let weekday = calendar.component(.weekday, from: date)
        return ["日", "一", "二", "三", "四", "五", "六"][weekday - 1]
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 2) {
                if showsWeekArrows {
                    weekArrow("chevron.left", disabled: false) {
                        selectedDate = DayKey.addingDays(-7, to: selectedDate)
                    }
                }
                ForEach(weekDates, id: \.self) { date in
                    dayCell(date)
                }
                if showsWeekArrows {
                    weekArrow("chevron.right", disabled: isCurrentWeek) {
                        selectedDate = DayKey.addingDays(7, to: selectedDate)
                    }
                }
                if let showsDatePicker {
                    Rectangle()
                        .fill(AppPalette.line)
                        .frame(width: 1, height: 22)
                    Button {
                        showsDatePicker.wrappedValue = true
                    } label: {
                        Image(systemName: "calendar")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(AppPalette.ink2)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("选择日期")
                }
            }
            if showsDateLabel {
                HStack(alignment: .firstTextBaseline) {
                    Text(Self.dateLabelFormatter.string(from: selectedDate))
                        .font(AppType.small.weight(.semibold))
                        .foregroundStyle(AppPalette.ink2)
                    Spacer(minLength: 0)
                    if !isToday {
                        Button("回到今天") {
                            selectedDate = today
                        }
                        .font(AppType.caption.weight(.medium))
                        .foregroundStyle(tint)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .animation(.snappy(duration: 0.2), value: key)
    }

    private func dayCell(_ date: Date) -> some View {
        let dateKey = DayKey.key(for: date)
        let isSelected = dateKey == key
        let isTodayCell = dateKey == DayKey.key(for: today)
        return Button {
            selectedDate = DayKey.startOfDay(date)
        } label: {
            VStack(spacing: 3) {
                Text(weekdayLabel(for: date))
                    .font(AppType.tiny.weight(.medium))
                Text("\(calendar.component(.day, from: date))")
                    .font(AppType.body.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            // C2：选中 = tint 14% 填充 + R12（不描边）；今日只上色字。
            .foregroundStyle(isSelected || isTodayCell ? tint : AppPalette.ink3)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(
                isSelected ? tint.opacity(0.14) : Color.clear,
                in: RoundedRectangle(cornerRadius: AppTheme.radius12, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.radius12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.dateLabelFormatter.string(from: date))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func weekArrow(_ systemName: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(disabled ? AppPalette.ink3.opacity(0.4) : AppPalette.ink2)
                .frame(width: 26, height: 42)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}
