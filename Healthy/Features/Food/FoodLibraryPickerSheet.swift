import SwiftUI
import SwiftData

/// 营养库食物选择器：饮食记录页不拍照、不写描述，也能直接从营养库挑食物记录。
///
/// 数据源与「本地营养库」完全一致：
/// - 常用饮食（FrequentFood，识别保存时自动累积）
/// - 我的食物（CustomFood 中 groupID == nil 的自建食物）
/// - 品牌分组（FoodGroup 下挂的 CustomFood，如麦当劳 / 瑞幸）
///
/// 只读：不新增 / 修改 / 删除任何库数据；确认后把选中的 `FoodItem` 交给调用方，
/// 由调用方按既有 `FoodItem.mealItem` 口径转成记录项。
struct FoodLibraryPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \CustomFood.name, order: .forward) private var customFoods: [CustomFood]
    @Query(sort: \FrequentFood.lastUsedAt, order: .reverse) private var frequentFoods: [FrequentFood]
    @Query(sort: \FoodGroup.sortOrder, order: .forward) private var groups: [FoodGroup]

    /// 确认回调：按「常用饮食 → 我的食物 → 品牌分组」的库内顺序返回选中食物。
    let onConfirm: ([FoodItem]) -> Void

    /// 伪分组 ID：常用饮食 / 我的食物在 SwiftData 里没有 FoodGroup 记录，筛选时用固定 key。
    private static let frequentFilterID = "picker.filter.frequent"
    private static let customFilterID = "picker.filter.custom"

    /// 搜索关键词（名称或关键词命中）。
    @State private var searchText = ""
    /// 当前分组筛选；nil 表示「全部」。
    @State private var groupFilter: String?
    /// 已选食物 id（CustomFood / FrequentFood 的 id，库内唯一）。
    @State private var selectedIDs: Set<String> = []

    // MARK: - 数据

    /// 选择器条目：食物 + 来源分组（来源只用于列表小字与筛选，不参与记录）。
    private struct Entry: Identifiable {
        /// 来源类型：常用饮食 / 自建食物（含品牌分组）。
        enum Kind {
            case frequent
            case custom
        }

        let food: FoodItem
        let kind: Kind
        /// nil 表示未分组（常用饮食 / 我的食物）。
        let groupID: String?
        /// 展示用来源名（「常用饮食」「我的食物」或品牌分组名）。
        let groupName: String?

        var id: String { food.id }
    }

    /// 全部可选条目。常用饮食跳过与自建食物同名的项，与识别服务的本地库口径保持一致，
    /// 避免同一食物在列表里出现两行。
    private var entries: [Entry] {
        var list: [Entry] = []
        let customNames = Set(customFoods.map { $0.name.lowercased() })
        for food in frequentFoods where !customNames.contains(food.name.lowercased()) {
            list.append(Entry(food: food.foodItem, kind: .frequent, groupID: nil, groupName: "常用饮食"))
        }
        for food in customFoods {
            let groupName = groups.first { $0.id == food.groupID }?.name
            list.append(
                Entry(
                    food: food.foodItem,
                    kind: .custom,
                    groupID: food.groupID,
                    groupName: food.groupID == nil ? "我的食物" : groupName
                )
            )
        }
        return list
    }

    /// 顶部筛选条：全部 + 有内容的来源（常用 / 我的食物 / 各品牌分组），带数量。
    private var filters: [(id: String?, title: String, count: Int)] {
        var items: [(id: String?, title: String, count: Int)] = [(nil, "全部", entries.count)]
        let frequentCount = entries.filter { $0.kind == .frequent }.count
        if frequentCount > 0 {
            items.append((Self.frequentFilterID, "常用饮食", frequentCount))
        }
        let myFoodsCount = entries.filter { $0.kind == .custom && $0.groupID == nil }.count
        if myFoodsCount > 0 {
            items.append((Self.customFilterID, "我的食物", myFoodsCount))
        }
        for group in groups {
            let count = entries.filter { $0.groupID == group.id }.count
            if count > 0 {
                items.append((group.id, group.name, count))
            }
        }
        return items
    }

    /// 当前展示的条目：搜索时全库搜（不叠加分组筛选，符合直觉），否则按选中的分组筛选。
    private var filteredEntries: [Entry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.filter { entry in
            if q.isEmpty, let groupFilter {
                switch groupFilter {
                case Self.frequentFilterID:
                    guard entry.kind == .frequent else { return false }
                case Self.customFilterID:
                    guard entry.kind == .custom, entry.groupID == nil else { return false }
                default:
                    guard entry.groupID == groupFilter else { return false }
                }
                return true
            }
            guard !q.isEmpty else { return true }
            if entry.food.name.lowercased().contains(q) { return true }
            return entry.food.keywords.contains { $0.lowercased().contains(q) }
        }
    }

    /// 选中项按库内顺序返回，保证写入记录清单的顺序稳定（不是点选顺序）。
    private var selectedFoods: [FoodItem] {
        entries.filter { selectedIDs.contains($0.id) }.map(\.food)
    }

    // MARK: - 视图

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            searchField
            if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                filterChips
            }
            Divider().overlay(AppPalette.line)
            ScrollView {
                LazyVStack(spacing: 8) {
                    if filteredEntries.isEmpty {
                        emptyHint
                    } else {
                        ForEach(filteredEntries) { entry in
                            row(entry)
                        }
                    }
                }
                .padding(.horizontal, AppTheme.cardMargin)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(AppScreenBackground(tone: .mint))
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    /// 顶部工具栏：取消 / 标题 / 确认添加（未选中时禁用）。
    private var toolbar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Text("取消")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppPalette.ink2)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(.tertiarySystemFill), in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 8)
            Text("选择食物")
                .font(.headline)
                .foregroundStyle(AppPalette.ink)
            Spacer(minLength: 8)
            Button(action: confirm) {
                Text(selectedFoods.isEmpty ? "添加" : "添加 \(selectedFoods.count) 项")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        selectedFoods.isEmpty ? AppPalette.ink4 : AppPalette.greenDeep,
                        in: Capsule()
                    )
            }
            .buttonStyle(.plain)
            .disabled(selectedFoods.isEmpty)
        }
        .padding(.horizontal, AppTheme.cardMargin)
        .padding(.vertical, 10)
        .background(Color(.systemBackground))
    }

    /// 搜索框：按名称 / 关键词过滤，搜索时隐藏分组筛选、全库匹配。
    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("搜索食物名称或关键词", text: $searchText)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        .overlay(Capsule().strokeBorder(AppPalette.line, lineWidth: 1))
        .padding(.horizontal, AppTheme.cardMargin)
        .padding(.bottom, 8)
    }

    /// 分组筛选：横向滚动胶囊，选中项绿底白字。
    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters, id: \.title) { filter in
                    let selected = groupFilter == filter.id
                    Button {
                        groupFilter = filter.id
                    } label: {
                        Text("\(filter.title) \(filter.count)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(selected ? .white : AppPalette.ink2)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                selected ? AppPalette.greenDeep : Color(.secondarySystemGroupedBackground),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, AppTheme.cardMargin)
        }
        .padding(.bottom, 10)
    }

    /// 单条食物行：图片 + 名称 + 份量 / 热量 / 来源 + 勾选圈，整行可点。
    private func row(_ entry: Entry) -> some View {
        let selected = selectedIDs.contains(entry.id)
        return Button {
            if selected {
                selectedIDs.remove(entry.id)
            } else {
                selectedIDs.insert(entry.id)
            }
        } label: {
            HStack(spacing: 12) {
                FoodRemoteIcon(
                    imageURL: entry.food.imageURL,
                    fallbackSymbol: entry.kind == .frequent ? "clock.arrow.circlepath" : "fork.knife",
                    size: 38
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.food.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppPalette.ink)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(entry.food.portion)
                        Text("·")
                        Text("\(Int(entry.food.nutrition.energyKcal.rounded())) 千卡")
                        if let groupName = entry.groupName, groupName != "常用饮食" {
                            Text("·")
                            Text(groupName)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(AppType.sectionTitle)
                    .foregroundStyle(selected ? AppPalette.greenDeep : AppPalette.ink4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                selected ? AppPalette.greenSoft.opacity(0.6) : Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: AppTheme.radius12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.food.name)，\(entry.food.portion)，\(Int(entry.food.nutrition.energyKcal.rounded())) 千卡")
        .accessibilityValue(selected ? "已选中" : "未选中")
    }

    /// 空态：营养库为空 / 搜索无结果。
    private var emptyHint: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(.tertiary)
            Text(searchText.isEmpty
                 ? "营养库还没有食物。到「设置 → 本地营养库」添加后即可直接选择。"
                 : "没有匹配的食物，换个名称或关键词试试。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    // MARK: - 动作

    /// 确认选择：把选中食物交给调用方并关闭面板。
    private func confirm() {
        let foods = selectedFoods
        guard !foods.isEmpty else { return }
        onConfirm(foods)
        dismiss()
    }
}
