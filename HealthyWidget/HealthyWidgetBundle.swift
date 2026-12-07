import WidgetKit
import SwiftUI

/// O2：iPhone 主屏小组件入口。目前只有「今日饮水」一个 widget，
/// 后续新增（如咖啡因）时加进 bundle 即可。
@main
struct HealthyWidgetBundle: WidgetBundle {
    var body: some Widget {
        WaterWidget()
    }
}
