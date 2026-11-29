import XCTest
@testable import MetroCommerce
final class SibAppTests: XCTestCase {
    func testCallbackValidation() throws {
        for url in ["metro://sibapp?purchase_id=p-123", "metro://?purchase_id=p-123"] {
            XCTAssertEqual(SibAppLink.purchaseID(from: try XCTUnwrap(URL(string: url))), "p-123")
        }
        for url in ["other://sibapp?purchase_id=p", "metro://evil?purchase_id=p", "metro://sibapp?purchase_id=p&purchase_id=q", "metro://sibapp?purchase_id=", "metro://sibapp?purchase_id=..%2Fp", "metro://sibapp/evil?purchase_id=p"] {
            XCTAssertNil(SibAppLink.purchaseID(from: try XCTUnwrap(URL(string: url))))
        }
    }
    func testPayloadCannotInjectQueryItems() throws {
        let url = try XCTUnwrap(SibAppLink.purchaseURL(packageID: "123", payload: "a&package=evil"))
        let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(query.count, 2)
        XCTAssertEqual(query.last?.value, "a&package=evil")
    }
    func testPhoneNormalization() {
        for number in ["۰۹۱۲۳۴۵۶۷۸۹", "+98 912 345 6789", "00989123456789", "9123456789"] {
            XCTAssertEqual(IranianPhone.normalize(number), "09123456789")
        }
        XCTAssertNil(IranianPhone.normalize("09123456789oops"))
        XCTAssertNil(IranianPhone.normalize("02112345678"))
    }
    func testEntitlementExpiryAndClockRollback() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let e = ProEntitlement(packageID: "p", expiresAt: now.addingTimeInterval(30 * 86400), verifiedAt: now)
        XCTAssertTrue(e.isActive(at: now))
        XCTAssertTrue(e.isActive(at: now.addingTimeInterval(71 * 3600)))
        XCTAssertTrue(e.isActive(at: now.addingTimeInterval(72 * 3600)))
        XCTAssertFalse(e.isActive(at: now.addingTimeInterval(30 * 86400)))
        XCTAssertFalse(e.isActive(at: now.addingTimeInterval(-600)))
        XCTAssertFalse(ProEntitlement(packageID: "p", expiresAt: now, verifiedAt: now).isActive(at: now))
    }
}
