import AppIntents
import SwiftUI
import WidgetKit

struct ShortcutWidgetOptions: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "光序快捷功能"
  @Parameter(title: "功能 1") var first: ShortcutAction?
  @Parameter(title: "功能 2") var second: ShortcutAction?
  @Parameter(title: "功能 3") var third: ShortcutAction?
  @Parameter(title: "功能 4") var fourth: ShortcutAction?

  static var parameterSummary: some ParameterSummary {
    When(widgetFamily: .equalTo, .systemSmall) {
      Summary { \.$first }
    } otherwise: {
      Summary {
        \.$first
        \.$second
        \.$third
        \.$fourth
      }
    }
  }
}

struct ShortcutEntry: TimelineEntry {
  let date = Date()
  let actions: [ShortcutAction]
  let icons: [String: String]
}

struct ShortcutProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> ShortcutEntry {
    ShortcutEntry(
      actions: [
        ShortcutAction(id: "schedule", name: "课表"), ShortcutAction(id: "bus", name: "校车"),
        ShortcutAction(id: "map", name: "校园地图"), ShortcutAction(id: "payment", name: "饭卡"),
      ], icons: [:])
  }

  private func entry(_ options: ShortcutWidgetOptions, _ context: Context) -> ShortcutEntry {
    let configured = [options.first, options.second, options.third, options.fourth]
    let ids = configured.prefix(context.family == .systemSmall ? 1 : 4).compactMap { $0?.id }
    let choices = ShortcutCatalog.choices
    let actions = ids.compactMap { id in
      choices[id].map { ShortcutAction(id: id, name: $0) }
    }
    return ShortcutEntry(actions: actions, icons: ShortcutCatalog.icons)
  }

  func snapshot(for configuration: ShortcutWidgetOptions, in context: Context) async
    -> ShortcutEntry
  {
    let value = entry(configuration, context)
    return context.isPreview && value.actions.isEmpty ? placeholder(in: context) : value
  }

  func timeline(for configuration: ShortcutWidgetOptions, in context: Context) async -> Timeline<
    ShortcutEntry
  > {
    Timeline(entries: [entry(configuration, context)], policy: .never)
  }
}

struct ShortcutWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: ShortcutEntry

  private func button(_ action: ShortcutAction, large: Bool) -> some View {
    let icon = entry.icons[action.id] ?? action.id
    return VStack(spacing: large ? 10 : 6) {
      Group {
        if icon.count == 1 {
          Text(icon)
        } else {
          Image(systemName: ShortcutCatalog.symbol(for: icon))
            .foregroundStyle(.tint)
        }
      }
      .font(.system(size: large ? 36 : 22, weight: .medium))
      .frame(width: large ? 72 : 44, height: large ? 72 : 44)
      .background(.tint.opacity(0.12), in: Circle())
      Text(action.name)
        .font(large ? .headline : .caption.weight(.medium))
        .lineLimit(2)
        .minimumScaleFactor(0.75)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  var body: some View {
    Group {
      if entry.actions.isEmpty {
        VStack(spacing: 8) {
          Image(systemName: "square.grid.2x2").font(.title2)
          Text("长按编辑小组件，选择已授权的功能")
            .font(.caption).multilineTextAlignment(.center)
        }
      } else if family == .systemSmall, let action = entry.actions.first {
        button(action, large: true).widgetURL(URL(string: "lumaris://action/\(action.id)"))
      } else {
        HStack(alignment: .center, spacing: 4) {
          ForEach(Array(entry.actions.enumerated()), id: \.offset) { _, action in
            if let url = URL(string: "lumaris://action/\(action.id)") {
              Link(destination: url) { button(action, large: false) }
            }
          }
        }
      }
    }
    .containerBackground(.background, for: .widget)
  }
}

struct ShortcutWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: ShortcutCatalog.widgetKind, intent: ShortcutWidgetOptions.self,
      provider: ShortcutProvider()
    ) { entry in
      ShortcutWidgetView(entry: entry)
    }
    .configurationDisplayName("光序快捷功能")
    .description("小号显示一个功能，中号最多显示四个。")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
