import AppIntents
import Flutter
import UIKit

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
        if choices != ShortcutCatalog.choices {
          defaults.set(choices, forKey: ShortcutCatalog.key)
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
    _ = handle(connectionOptions.urlContexts)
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
