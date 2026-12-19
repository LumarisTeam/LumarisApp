import AppIntents
import SwiftUI
import WidgetKit

struct LumarisControlConfiguration: ControlConfigurationIntent {
  static var title: LocalizedStringResource = "光序快捷功能"
  @Parameter(title: "功能") var action: ShortcutAction
}

struct TodayCoursesWidgetControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    AppIntentControlConfiguration(
      kind: ShortcutCatalog.controlKind, intent: LumarisControlConfiguration.self
    ) { configuration in
      let action = configuration.action
      ControlWidgetButton(action: OpenLumarisAction(target: action)) {
        Label(action.name, systemImage: ShortcutCatalog.symbol(for: action.id))
      }
    }
    .displayName("光序快捷功能")
    .description("选择一个已授权的功能，从控制中心或锁定屏幕打开。")
  }
}
