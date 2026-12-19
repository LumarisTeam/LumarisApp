import WebKit
import XCTest

@testable import Runner

final class ReservationViewTests: XCTestCase {
  @MainActor
  func testEachVisitUsesSeparateTemporaryStorage() {
    let first = ReservationView.makeConfiguration()
    let second = ReservationView.makeConfiguration()
    XCTAssertFalse(first.websiteDataStore.isPersistent)
    XCTAssertFalse(first.websiteDataStore === second.websiteDataStore)
    XCTAssertEqual(first.userContentController.userScripts.count, 1)
    XCTAssertTrue(first.userContentController.userScripts[0].isForMainFrameOnly)
  }

  @MainActor
  func testOnlyCampusHTTPSNavigationIsAllowed() throws {
    for address in ["https://libspace.xauat.edu.cn/h5/", "https://auth.xauat.edu.cn/login"] {
      XCTAssertTrue(ReservationView.allowed(try XCTUnwrap(URL(string: address))))
    }
    for address in [
      "http://libspace.xauat.edu.cn/", "https://libspace.xauat.edu.cn.example.org/",
      "https://notxauat.edu.cn/", "https://user@xauat.edu.cn/", "https://xauat.edu.cn:8443/",
    ] {
      XCTAssertFalse(ReservationView.allowed(try XCTUnwrap(URL(string: address))), address)
    }
  }
}

final class ShortcutTests: XCTestCase {
  func testOnlyCanonicalActionLinksAreAccepted() throws {
    for id in ["payment.qrcode", "bus", "tool.a_9-X"] {
      XCTAssertEqual(
        ShortcutCatalog.actionID(try XCTUnwrap(URL(string: "lumaris://action/\(id)"))), id)
    }
    for url in [
      "https://action/bus", "lumaris://action/", "lumaris://other/bus",
      "lumaris://action/bus?source=launcher", "lumaris://action/a/b",
      "lumaris://action/%2F", "lumaris://action/" + String(repeating: "a", count: 513),
    ] {
      XCTAssertNil(ShortcutCatalog.actionID(try XCTUnwrap(URL(string: url))))
    }
  }

  @MainActor
  func testColdAndWarmRequestsAreDeliveredOnce() {
    let inbox = ShortcutInbox()
    inbox.open("bus")
    var received = [ShortcutInbox.Request]()
    let cold = inbox.connect { received.append($0) }
    XCTAssertEqual(cold?["id"], "bus")
    XCTAssertEqual(cold?["source"], "external")
    inbox.open("schedule")
    XCTAssertEqual(received.map { $0["id"] }, ["schedule"])
    XCTAssertNil(inbox.connect { _ in })
  }
}

final class ShortcutMenuTests: XCTestCase {
  @MainActor
  func testMenuPreservesOrderAndSkipsUnavailableActions() {
    let items = ShortcutBridge.menuItems(
      order: ["missing", "bus", "map", "payment", "schedule", "tools"],
      titles: ["map": "地图", "bus": "校车", "payment": "饭卡", "schedule": "课表", "tools": "工具"])
    XCTAssertEqual(items.map(\.localizedTitle), ["校车", "地图", "饭卡", "课表"])
    XCTAssertEqual(items.first?.type, "lumaris.menu.bus")
  }
}
