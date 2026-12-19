import AppIntents
import Flutter
import UIKit
import WidgetKit

@available(iOS 16, *)
struct LumarisShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: OpenLumarisAction(),
      phrases: ["用\(.applicationName)打开\(\.$target)", "打开\(.applicationName)快捷功能"],
      shortTitle: "打开光序功能",
      systemImageName: "square.grid.2x2"
    )
  }
}

@MainActor
final class ShortcutBridge {
  static let menuPrefix = "lumaris.menu."
  static func menuItems(order: [String], titles: [String: String]) -> [UIApplicationShortcutItem] {
    order.filter { titles[$0] != nil }.prefix(4).compactMap { id in
      guard let title = titles[id] else { return nil }
      return UIApplicationShortcutItem(
        type: menuPrefix + id, localizedTitle: title, localizedSubtitle: nil,
        icon: UIApplicationShortcutIcon(systemImageName: ShortcutCatalog.symbol(for: id)))
    }
  }

  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "lumaris/actions", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(FlutterMethodNotImplemented) }
      switch call.method {
      case "ready":
        let pending = ShortcutInbox.shared.connect { [weak self] request in
          self?.channel.invokeMethod("open", arguments: request)
        }
        result(pending)
      case "sync":
        guard let data = call.arguments as? [String: Any],
              let choices = data["choices"] as? [String: String],
              let defaults = UserDefaults(suiteName: ShortcutCatalog.group) else {
          return result(FlutterError(code: "sync", message: "Missing shortcut catalog", details: nil))
        }
        if let menu = data["menu"] as? [String: String], let order = data["menuOrder"] as? [String] {
          UIApplication.shared.shortcutItems = Self.menuItems(order: order, titles: menu)
        }
        if choices != ShortcutCatalog.choices {
          defaults.set(choices, forKey: ShortcutCatalog.key)
          if #available(iOS 18, *) {
            ControlCenter.shared.reloadControls(ofKind: ShortcutCatalog.controlKind)
          }
          if #available(iOS 16, *) { LumarisShortcuts.updateAppShortcutParameters() }
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

final class LumarisSceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let item = connectionOptions.shortcutItem {
      _ = handle(item)
    } else {
      _ = handle(connectionOptions.urlContexts)
    }
  }

  override func windowScene(_ windowScene: UIWindowScene,
                            performActionFor shortcutItem: UIApplicationShortcutItem,
                            completionHandler: @escaping (Bool) -> Void) {
    completionHandler(handle(shortcutItem))
  }

  private func handle(_ item: UIApplicationShortcutItem) -> Bool {
    guard item.type.hasPrefix(ShortcutBridge.menuPrefix) else { return false }
    let id = String(item.type.dropFirst(ShortcutBridge.menuPrefix.count))
    guard !id.isEmpty else { return false }
    ShortcutInbox.shared.open(id, source: "launcher")
    return true
  }

  override func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
    if !handle(contexts) { super.scene(scene, openURLContexts: contexts) }
  }

  private func handle(_ contexts: Set<UIOpenURLContext>) -> Bool {
    guard let id = contexts.compactMap({ ShortcutCatalog.actionID($0.url) }).first else { return false }
    ShortcutInbox.shared.open(id)
    return true
  }
}
