import AppIntents
import SwiftUI
import WidgetKit

struct LumarisControlConfiguration: ControlConfigurationIntent {
  static var title: LocalizedStringResource = "光序快捷功能"
  @Parameter(title: "功能") var action: ShortcutAction?
}

struct TodayCoursesWidgetControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    AppIntentControlConfiguration(
      kind: ShortcutCatalog.controlKind, intent: LumarisControlConfiguration.self
    ) { configuration in
      let action = configuration.action
      let id = action?.id ?? ""
      let icon = ShortcutCatalog.icons[id] ?? id
      let intent = action.map { OpenLumarisAction(target: $0) } ?? OpenLumarisAction()
      ControlWidgetButton(action: intent) {
        Label(
          action?.name ?? "选择功能",
          systemImage: action == nil
            ? "square.grid.2x2" : ShortcutCatalog.symbol(for: icon.count == 1 ? id : icon))
      }
    }
    .displayName("光序快捷功能")
    .description("选择一个已授权的功能，从控制中心或锁定屏幕打开。")
  }
}
