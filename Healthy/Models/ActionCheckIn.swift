import Foundation
import SwiftData

@Model
final class ActionCheckIn {
    var dayKey: String
    var kindRaw: String
    var amount: Double
    var note: String?
    var createdAt: Date
    /// 写回 HealthKit 时使用的稳定同步 ID；旧记录为空，首次对账时补齐后持久化。
    var syncID: String?
    /// 饮品快捷项附带的碳水 / 蛋白质 / 脂肪（JSON 编码的 IntakeNutrition）。
    /// 只有咖啡因饮品打卡才有值，写回健康 App 时生成额外的营养样本。
    var nutritionJSON: String?
    /// 食物识别打卡的识别来源：ai / local；仅作记录与展示，不参与计算。
    var recognitionSource: String?
    /// 餐次（MealSlot.rawValue）。仅 meal 打卡有值；旧记录为 nil，展示时按用餐时刻推断。
    var mealSlotRaw: String?
    /// 保存时算好的单餐健康评分（0–100）；旧记录 / 非 meal 打卡为 nil。
    var mealScore: Double?
    /// 这一餐的逐样食物明细（`[MealItem]` 的 JSON 编码）。
    /// 有值时记录编辑页按「每样食物」逐项编辑，改数量会等比缩放该样营养；
    /// 旧记录为 nil，展示 / 编辑时按 `mealItemsForDisplay` 生成一个占位项，统一走食材清单口径。
    var mealItemsJSON: String?
    /// 识别时拍的食物照片（JPEG 压缩后存入）。旧记录的单张照片，详情页展示时作为兜底。
    /// 注意：这两个照片列必须保留 `@Attribute(.externalStorage)`，不能回退。
    /// 2026-12-04 真机实测：加外置后旧行内 blob 没有清掉，`default.store` 从 19MB 涨到 31MB，
    /// 读取收益为零；但真机库已经被这个模型版本迁移过，回退属性会让 SwiftData 判定模型版本倒退，
    /// `ModelContainer(for:)` 抛错 → `fatalError`、App 点开即闪退（当日 14:25 崩溃复现）。
    /// 打卡卡顿不靠这个属性，靠 `LocalIntakeQuery` 收窄查询解决。
    @Attribute(.externalStorage) var photoData: Data?
    /// 识别时的多张食物照片（JPEG 压缩后逐张存入）。多图识别保存时写入；nil / 空数组表示无多图，
    /// 展示时回退到旧的单张 `photoData`。同上，外置属性不能回退；必须可选，否则轻量迁移失败。
    @Attribute(.externalStorage) var photoDataList: [Data]?

    init(
        dayKey: String,
        kindRaw: String,
        amount: Double,
        note: String? = nil,
        syncID: String? = nil,
        /// 打卡页允许选择当天任意时刻（顶部时间选择器），默认沿用当前时间。
        createdAt: Date = .now,
        nutritionJSON: String? = nil,
        recognitionSource: String? = nil,
        mealSlotRaw: String? = nil,
        mealScore: Double? = nil,
        mealItemsJSON: String? = nil,
        photoData: Data? = nil,
        photoDataList: [Data]? = nil
    ) {
        self.dayKey = dayKey
        self.kindRaw = kindRaw
        self.amount = amount
        self.note = note
        self.createdAt = createdAt
        self.syncID = syncID ?? UUID().uuidString
        self.nutritionJSON = nutritionJSON
        self.recognitionSource = recognitionSource
        self.mealSlotRaw = mealSlotRaw
        self.mealScore = mealScore
        self.mealItemsJSON = mealItemsJSON
        self.photoData = photoData
        self.photoDataList = photoDataList
    }

    /// 详情页展示用的照片列表：优先多图，空则回退旧的单张照片，都没有返回空数组。
    var displayPhotos: [Data] {
        if let photoDataList, !photoDataList.isEmpty { return photoDataList }
        if let photoData { return [photoData] }
        return []
    }

    /// 该条饮食记录的餐次：优先用保存时的选择，旧记录按 createdAt 推断。
    var mealSlot: MealSlot? {
        guard kindRaw == "meal" else { return nil }
        if let raw = mealSlotRaw, let slot = MealSlot(rawValue: raw) { return slot }
        return MealSlot.infer(from: createdAt)
    }

    /// 该条饮食记录的营养；无 JSON 时返回零值。
    var nutrition: IntakeNutrition {
        nutritionJSON
            .flatMap { $0.data(using: .utf8) }
            .flatMap { try? JSONDecoder().decode(IntakeNutrition.self, from: $0) }
            ?? .zero
    }

    /// 这一餐的逐样食物明细；旧记录（无分项数据）返回空数组。
    /// 解析失败也返回空数组，调用方用 `mealItemsForDisplay` 兜底。
    var mealItems: [MealItem] {
        guard let json = mealItemsJSON, let data = json.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([MealItem].self, from: data)) ?? []
    }

    /// 详情页 / 食材清单编辑页统一使用的食物明细：新记录用逐样数据；
    /// 旧记录（无分项数据）按「核心名称 + 整餐营养」合成一个占位项，单位按营养里是否有水 / 咖啡因推断。
    /// 这样无论新旧记录，详情都按「食材清单」展示，编辑也都能逐项补充 / 修正。
    var mealItemsForDisplay: [MealItem] {
        let stored = mealItems
        if !stored.isEmpty { return stored }
        let n = nutrition
        let split = MealNoteParts.splitTitleAndRemark(note)
        let name = split.title.isEmpty ? "饮食" : split.title
        // 只有水 / 咖啡因、没有固体营养时按毫升，否则按克；数量固定 100，营养即整餐值。
        let unit = (n.energyKcal == 0 && n.carbsG == 0 && n.proteinG == 0 && n.fatG == 0 && n.waterMl > 0) ? "ml" : "g"
        return [MealItem(name: name, portionAmount: 100, portionUnit: unit, perPortion: n)]
    }

    /// 写入逐样食物明细（nil / 空数组表示清空分项数据）。
    func setMealItems(_ items: [MealItem]) {
        guard !items.isEmpty, let data = try? JSONEncoder().encode(items) else {
            mealItemsJSON = nil
            return
        }
        mealItemsJSON = String(data: data, encoding: .utf8)
    }

    /// 取得可稳定复用的同步 ID；旧数据为空时生成并写回属性，由调用方负责保存。
    func ensureSyncID() -> String {
        if let syncID, !syncID.isEmpty { return syncID }
        let generated = UUID().uuidString
        self.syncID = generated
        return generated
    }

    /// 饮品打卡（咖啡因）联动的「含水量」喝水记录，其 syncID 由咖啡因打卡的 syncID 派生，
    /// 删除咖啡因记录时可据此一并删除关联喝水记录，无需新增模型字段。
    static func linkedWaterSyncID(for caffeineSyncID: String) -> String {
        "linked.\(caffeineSyncID)"
    }
}

/// 打卡表查询入口：显式排除食物照片列。
///
/// 背景（2026-12-04 真机日志）：打卡表 114 行里有 46 条 meal 记录带照片，
/// `photoData` + `photoDataList` 合计约 14.7MB。任何 `FetchDescriptor<ActionCheckIn>()`
/// 全表查询都会把这些 blob 一并读进内存——打卡页打开、每次 +100ml 落库、每次同步对账都会重复一次，
/// 是「记录饮水 / 咖啡因」卡顿的主因。
/// 这里用 `propertiesToFetch` 只取业务需要的列，照片列保持不读（真要展示照片的页面另行显式 fetch）。
@MainActor
enum LocalIntakeQuery {
    /// 打卡页 / 对账 / 合并真正读取的列，不含两张照片列。
    static let lightProperties: [PartialKeyPath<ActionCheckIn>] = [
        \ActionCheckIn.dayKey,
        \ActionCheckIn.kindRaw,
        \ActionCheckIn.amount,
        \ActionCheckIn.note,
        \ActionCheckIn.createdAt,
        \ActionCheckIn.syncID,
        \ActionCheckIn.nutritionJSON,
        \ActionCheckIn.recognitionSource,
        \ActionCheckIn.mealSlotRaw,
        \ActionCheckIn.mealScore,
        \ActionCheckIn.mealItemsJSON,
    ]

    /// 构造不带照片列的查询；predicate / 排序由调用方决定。
    static func descriptor(
        predicate: Predicate<ActionCheckIn>? = nil,
        sortBy: [SortDescriptor<ActionCheckIn>] = []
    ) -> FetchDescriptor<ActionCheckIn> {
        var descriptor = FetchDescriptor<ActionCheckIn>(predicate: predicate, sortBy: sortBy)
        descriptor.propertiesToFetch = lightProperties
        return descriptor
    }

    /// 某天某类型的本 App 打卡（水 / 咖啡因）：这两类记录本来就没有照片，
    /// 加谓词后既不会扫到 meal 行，也不会触发大 blob 读取。
    static func entries(
        dayKey: String,
        kindRaw: String,
        in context: ModelContext
    ) -> [IntakeEntry] {
        let descriptor = descriptor(
            predicate: #Predicate { $0.dayKey == dayKey && $0.kindRaw == kindRaw },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        let rows = (try? context.fetch(descriptor)) ?? []
        return rows.compactMap { check -> IntakeEntry? in
            guard let syncID = check.syncID, !syncID.isEmpty else { return nil }
            return IntakeEntry(
                id: "local-\(syncID)",
                date: check.createdAt,
                amount: check.amount,
                origin: .local,
                syncID: syncID
            )
        }
    }
}

// configured by qoder
