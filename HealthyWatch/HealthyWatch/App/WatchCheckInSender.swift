import Foundation
import WatchConnectivity

/// O7：手表打卡成功后回传 iPhone，让手机端不用等 HealthKit 云同步的未知延迟。
///
/// 通道验证结论（盘点文档标注的「需验证」项）：
/// - `sendMessage(_:replyHandler:errorHandler:)` 只在两端会话已激活且 `isReachable`
///   （iPhone 侧 App 正在运行）时立即送达；不可达时直接进 errorHandler，不会排队 ——
///   适合「手机就在旁边」的高频打卡场景；
/// - `transferUserInfo` 由系统排队、按序投递，iPhone App 不在前台时挂在队列里，
///   上线后送达；卸载重装 / 重新配对后系统会重投 currentUserInfo，
///   因此 iPhone 端必须按 payload 幂等去重（见 iPhone 侧 `WatchCheckInRelay`）。
/// 本机写入永远先行：回传失败只记日志，绝不影响已落 HealthKit 的打卡。
enum WatchCheckInSender {
    /// 键名与 iPhone 侧 `WatchCheckInRelay` 保持一致。
    /// 手表与 iPhone 无法共享源码文件，两侧改动必须人工同步。
    static let kindKey = "kind"
    static let amountKey = "amountMl"
    static let dateKey = "date"
    static let syncIDKey = "syncID"
    static let waterKind = "water"
    static let caffeineKind = "caffeine"

    /// 发送一条打卡回传。
    /// - Parameters:
    ///   - kind: `waterKind` / `caffeineKind`。
    ///   - amount: 喝水为毫升，咖啡因为毫克。
    ///   - syncID: 与手表本机 HealthKit 样本对应的稳定标识（有的话优先复用样本的 syncId）。
    static func send(kind: String, amount: Double, date: Date = .now, syncID: String) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        // 会话未激活（刚启动还没激活完成）时直接放弃：下次打卡会重试，
        // 且 HealthKit 云同步本身就是兜底通道，不为了赶这一次去强行 activate。
        guard session.activationState == .activated else { return }
        let message: [String: Any] = [
            kindKey: kind,
            amountKey: amount,
            dateKey: date.timeIntervalSince1970,
            syncIDKey: syncID,
        ]
        if session.isReachable {
            // 立即送达；失败（手机刚离线 / 投递超时）退回排队通道，保证最终送达。
            session.sendMessage(message, replyHandler: nil) { error in
                #if DEBUG
                print("[WatchCheckInSender] sendMessage 失败，转排队通道: \(error.localizedDescription)")
                #endif
                session.transferUserInfo(message)
            }
        } else {
            session.transferUserInfo(message)
        }
    }
}
