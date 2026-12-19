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
      "https://notxauat.edu.cn/", "https://user@xauat.edu.cn/", "https://xauat.edu.cn:8443/"
    ] {
      XCTAssertFalse(ReservationView.allowed(try XCTUnwrap(URL(string: address))), address)
    }
  }
}
