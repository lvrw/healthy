import Foundation

/// O7：手表打卡回传 payload 的解析与幂等去重（纯逻辑，供单元测试）。
///
/// 数据权威约定：手表打卡的数量本身仍以 HealthKit 云同步到 iPhone 的手表样本为唯一权威，
/// 手机端收到 payload 后只做「去重 → 触发一次同步刷新」，**不重复搬运数量**
/// （不在手机端另写样本或打卡），避免与 HealthKit 的双向复制叠加成双计。
///
/// 去重规则（对齐 `WaterShared` 按 id 去重 + `MealSyncReconciler` 容差思路）：
/// 1. 同一 syncID 视为同一条；
/// 2. 不同 syncID 但类型相同、时间差 ≤1 秒且数量差在容差内（水 ±5ml / 咖啡因 ±1mg）
///    也视为同一条 —— 覆盖 sendMessage 失败转 transferUserInfo、卸载重装后
///    系统重投 currentUserInfo 等同一杯水出现两条 payload 的场景。
///    时间与数量必须同时落在容差内才算重复：同一时刻但数量不同的两次打卡
///    （例如连点两次不同容量）不该被误吞。
enum WatchCheckInRelay {
    static let kindKey = "kind"
    static let amountKey = "amountMl"
    static let dateKey = "date"
    static let syncIDKey = "syncID"
    static let waterKind = "water"
    static let caffeineKind = "caffeine"
    /// 数量容差：与 MealSyncReconciler 的水量（5ml）/ 咖啡因（1mg）容差一致。
    static let waterToleranceMl = 5.0
    static let caffeineToleranceMg = 1.0
    /// 时间容差（秒）：与 reconciler 的 dateToleranceSeconds 一致。
    static let dateToleranceSeconds: TimeInterval = 1.0

    struct Payload: Sendable, Equatable, Codable {
        let kind: String
        /// 喝水为毫升，咖啡因为毫克（沿用 kind 区分，字段名保持与手表端一致）。
        let amountMl: Double
        let date: Date
        let syncID: String
    }

    /// 从 WCSession 投递的字典解析 payload；格式不符 / 数量或时间非法时返回 nil。
    /// 数值可能以 NSNumber 桥接进来，统一走 Double 桥接而不是直接 as? Double。
    static func parse(_ dictionary: [String: Any]) -> Payload? {
        guard let kind = dictionary[kindKey] as? String,
              kind == waterKind || kind == caffeineKind,
              let amount = dictionary[amountKey] as? NSNumber,
              amount.doubleValue.isFinite,
              amount.doubleValue > 0,
              let timestamp = dictionary[dateKey] as? NSNumber,
              timestamp.doubleValue.isFinite,
              timestamp.doubleValue > 0,
              let syncID = dictionary[syncIDKey] as? String,
              !syncID.isEmpty
        else { return nil }
        return Payload(
            kind: kind,
            amountMl: amount.doubleValue,
            date: Date(timeIntervalSince1970: timestamp.doubleValue),
            syncID: syncID
        )
    }

    /// 是否与已处理过的 payload 重复（规则见文件头注释）。
    static func isDuplicate(_ payload: Payload, in received: [Payload]) -> Bool {
        received.contains { record in
            record.syncID == payload.syncID
                || (record.kind == payload.kind
                    && abs(record.date.timeIntervalSince(payload.date)) <= dateToleranceSeconds
                    && abs(record.amountMl - payload.amountMl) <= tolerance(for: payload.kind))
        }
    }

    static func tolerance(for kind: String) -> Double {
        kind == caffeineKind ? caffeineToleranceMg : waterToleranceMl
    }

    /// 已处理 payload 的持久化队列：防止重装 / 重新配对后系统重投同一批 userInfo。
    /// 定长截断，只保留最近 `maxCount` 条 —— 更早的打卡早已通过 HealthKit 同步收敛，无需再防重。
    enum Store {
        static let storageKey = "healthy.watchCheckIn.received"
        static let maxCount = 200

        static func load(defaults: UserDefaults = .standard) -> [Payload] {
            guard let data = defaults.data(forKey: storageKey) else { return [] }
            return (try? JSONDecoder().decode([Payload].self, from: data)) ?? []
        }

        /// 追加一条并持久化；超出上限时丢弃最早的记录。
        static func record(_ payload: Payload, defaults: UserDefaults = .standard) {
            var received = load(defaults: defaults)
            received.append(payload)
            if received.count > maxCount {
                received.removeFirst(received.count - maxCount)
            }
            if let data = try? JSONEncoder().encode(received) {
                defaults.set(data, forKey: storageKey)
            }
        }
    }
}
