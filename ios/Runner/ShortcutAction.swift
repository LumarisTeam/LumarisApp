import AppIntents
import Foundation

enum ShortcutCatalog {
  static let widgetKind = "com.example.iosClubApp.action.widget"
  static let iconKey = "lumaris.action.icons"
  static var icons: [String: String] {
    UserDefaults(suiteName: group)?.dictionary(forKey: iconKey) as? [String: String] ?? [:]
  }
  static let controlKind = "com.example.iosClubApp.action.control"
  static func symbol(for id: String) -> String {
    switch id {
    case "payment": return "creditcard"
    case "payment.qrcode": return "qrcode"
    case "bus": return "bus"
    case "electricity": return "bolt"
    case "map": return "map"
    case "tools": return "briefcase"
    case "schedule": return "calendar"
    case "score": return "chart.bar"
    case "program": return "book"
    case "schedule.custom": return "pencil"
    case "schedule.import": return "arrow.down.doc"
    case "schedule.warehouse": return "archivebox"
    case "schedule.settings", "settings": return "gear"
    case "schedule.style": return "paintbrush"
    case "profile": return "person"
    case "help": return "questionmark.circle"
    case "feedback": return "bubble.left"
    case "permissions": return "lock"
    case "privacy": return "shield"
    case "agreement": return "doc.text"
    case "license": return "doc"
    case "author": return "person.2"
    default: return "link"
    }
  }

  static let group = "group.com.example.iosClubApp.widget"
  static let key = "lumaris.action.choices"
  static var choices: [String: String] {
    UserDefaults(suiteName: group)?.dictionary(forKey: key) as? [String: String] ?? [:]
  }

  static func actionID(_ url: URL) -> String? {
    let prefix = "lumaris://action/"
    guard url.absoluteString.hasPrefix(prefix) else { return nil }
    let id = String(url.absoluteString.dropFirst(prefix.count))
    guard (1...512).contains(id.utf8.count), id != ".", id != "..",
      id.utf8.allSatisfy({ byte in
        (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte)
          || [45, 46, 95].contains(byte)
      })
    else { return nil }
    return id
  }
}

// A scene or intent can arrive before the implicit Flutter engine's first frame.
@MainActor
final class ShortcutInbox {
  static let shared = ShortcutInbox()
  typealias Request = [String: String]
  private var pending: Request?
  private var deliver: ((Request) -> Void)?

  func open(_ id: String, source: String = "external") {
    let request = ["id": id, "source": source, "request": UUID().uuidString]
    if let deliver { deliver(request) } else { pending = request }
  }

  func connect(_ handler: @escaping (Request) -> Void) -> Request? {
    deliver = handler
    defer { pending = nil }
    return pending
  }
}

@available(iOS 16, *)
struct ShortcutAction: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "光序功能"
  static let defaultQuery = ShortcutQuery()
  let id: String
  let name: String
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

@available(iOS 16, *)
struct ShortcutQuery: EntityQuery {
  func entities(for identifiers: [String]) async throws -> [ShortcutAction] {
    let choices = ShortcutCatalog.choices
    return identifiers.compactMap { id in
      choices[id].map { ShortcutAction(id: id, name: $0) }
    }
  }

  func suggestedEntities() async throws -> [ShortcutAction] {
    ShortcutCatalog.choices.map { ShortcutAction(id: $0.key, name: $0.value) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
}

@available(iOS 16, *)
struct OpenLumarisAction: OpenIntent {
  static var title: LocalizedStringResource = "打开光序功能"
  static var openAppWhenRun: Bool { true }
  static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
  @Parameter(title: "功能") var target: ShortcutAction
  static var parameterSummary: some ParameterSummary { Summary("打开 \(\.$target)") }

  init() {}
  init(target: ShortcutAction) { self.target = target }

  @MainActor
  func perform() async throws -> some IntentResult {
    ShortcutInbox.shared.open(target.id)
    return .result()
  }
}
