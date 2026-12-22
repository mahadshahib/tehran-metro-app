import XCTest
@testable import MetroCommerce
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class StubProtocol: URLProtocol, @unchecked Sendable {
    static var respond: ((URLRequest) throws -> (Int, String))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let (status, body) = try Self.respond!(request)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

final class SibAppClientTests: XCTestCase {
    private var session: URLSession!
    private var client: SibAppClient!
    private let now = Date(timeIntervalSince1970: 1768435200) // 2026-01-15 UTC
    private let purchase = "{\"id\":\"p1\",\"target\":{\"application\":{\"id\":\"app\"},\"package\":{\"id\":\"monthly\"}}}"
    override func setUp() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        session = URLSession(configuration: config)
        client = SibAppClient(secret: "test-key", applicationID: "app", packageID: "monthly", session: session)
    }
    override func tearDown() { session.invalidateAndCancel(); StubProtocol.respond = nil }

    private func install(end: String = "2026-02-01T00:00:00Z", validation: String? = nil, page: String? = nil) {
        let purchase = self.purchase
        StubProtocol.respond = { request in
            XCTAssertEqual(request.url?.host, "api.sibapp.net")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Secret-Key"), "test-key")
            let path = request.url!.path
            if path.contains("by_phone_number") {
                XCTAssertTrue(path.hasSuffix("09123456789"))
                return (200, page ?? "{\"list\":[\(purchase)],\"meta\":{\"has_next\":false}}")
            }
            if path.hasSuffix("/validate") { return (200, validation ?? purchase) }
            return (200, "{\"start\":\"2026-01-01T00:00:00Z\",\"end\":\"\(end)\",\"target\":{\"application\":{\"id\":\"app\"}}}")
        }
    }
    func testRestoreUsesThreeOfficialEndpointsAndNormalizesPhone() async throws {
        install()
        let e = try await client.restore(phone: "+98 912 345 6789", at: now)
        XCTAssertEqual(e?.packageID, "monthly")
        XCTAssertEqual(e?.expiresAt, SibAppClient.parseDate("2026-02-01T00:00:00Z"))
        XCTAssertEqual(e?.verifiedAt, now)
    }
    func testExpiredSubscriptionDoesNotUnlock() async throws {
        install(end: "2026-01-14T00:00:00Z")
        let e = try await client.restore(phone: "09123456789", at: now)
        XCTAssertNil(e)
    }
    func testUnknownCallbackDoesNotHideActivePurchase() async throws {
        install()
        let e = try await client.restore(phone: "09123456789", purchaseID: "other", at: now)
        XCTAssertEqual(e?.packageID, "monthly")
    }
    func testStartAheadOfDeviceClockStillUnlocks() async throws {
        install()
        let e = try await client.restore(phone: "09123456789", at: SibAppClient.parseDate("2025-12-31T23:58:00Z")!)
        XCTAssertNotNil(e)
    }
    func testOneFailingPurchaseDoesNotHidePaidOne() async throws {
        let good = purchase, bad = purchase.replacingOccurrences(of: "p1", with: "p0")
        StubProtocol.respond = { request in
            let path = request.url!.path
            if path.contains("by_phone_number") { return (200, "{\"list\":[\(bad),\(good)],\"meta\":{\"has_next\":false}}") }
            if path.contains("/p0/") { return (404, "{}") }
            if path.hasSuffix("/validate") { return (200, good) }
            return (200, "{\"start\":\"2026-01-01T00:00:00Z\",\"end\":\"2026-02-01T00:00:00Z\",\"target\":{\"application\":{\"id\":\"app\"}}}")
        }
        let e = try await client.restore(phone: "09123456789", at: now)
        XCTAssertNotNil(e)
    }
    func testZeroLengthPackageHasNoSaving() {
        let monthly = SibAppPackage(id: "m", priceToman: 99_000, lengthDays: 30)
        XCTAssertEqual(SibAppPackage(id: "a", priceToman: 999_000, lengthDays: 0).savingPercent(comparedTo: monthly), 0)
    }
    func testCallbackMustBeInPhonesPurchases() async throws {
        install(page: "{\"list\":[],\"meta\":{\"has_next\":false}}")
        do {
            _ = try await client.restore(phone: "09123456789", purchaseID: "stolen", at: now)
            XCTFail("Unowned callback must be rejected")
        } catch { XCTAssertEqual(error as? SibAppError, .purchaseNotOwned) }
    }
    func testWrongPackageInValidationRejected() async throws {
        install(validation: purchase.replacingOccurrences(of: "monthly", with: "other"))
        do {
            _ = try await client.restore(phone: "09123456789", at: now)
            XCTFail("Wrong package must be rejected")
        } catch { XCTAssertEqual(error as? SibAppError, .invalidPurchase) }
    }
    func testWrongAppInValidationRejected() async throws {
        install(validation: purchase.replacingOccurrences(of: "\"app\"", with: "\"other\""))
        do {
            _ = try await client.restore(phone: "09123456789", at: now)
            XCTFail("Wrong app must be rejected")
        } catch { XCTAssertEqual(error as? SibAppError, .invalidPurchase) }
    }
    func testNoPurchasesReturnsNoEntitlement() async throws {
        install(page: "{\"list\":[],\"meta\":{\"has_next\":false}}")
        let e = try await client.restore(phone: "09123456789", at: now)
        XCTAssertNil(e)
    }
    func testFailureDoesNotBecomeEmptySubscription() async throws {
        StubProtocol.respond = { _ in (503, "{}") }
        do {
            _ = try await client.restore(phone: "09123456789", at: now)
            XCTFail("Outage must throw")
        } catch { XCTAssertEqual(error as? SibAppError, .unavailable(503)) }
    }
    func testMissingPaginationMetadataRejected() async throws {
        install(page: "{\"list\":[]}")
        do {
            _ = try await client.restore(phone: "09123456789", at: now)
            XCTFail("Incomplete provider response must be rejected")
        } catch { XCTAssertEqual(error as? SibAppError, .invalidResponse) }
    }
    func testPaginationIncludesLaterPurchases() async throws {
        let purchase = self.purchase
        StubProtocol.respond = { request in
            if request.url!.path.contains("by_phone_number") {
                let first = request.url!.query!.contains("page=1&")
                return (200, "{\"list\":\(first ? "[]" : "[" + purchase + "]"),\"meta\":{\"has_next\":\(first ? "true" : "false")}}")
            }
            if request.url!.path.hasSuffix("/validate") { return (200, purchase) }
            return (200, "{\"start\":\"2026-01-01T00:00:00Z\",\"end\":\"2026-02-01T00:00:00Z\",\"target\":{\"application\":{\"id\":\"app\"}}}")
        }
        let e = try await client.restore(phone: "09123456789", at: now)
        XCTAssertNotNil(e)
    }
    func testNumericProviderIdentifiersSupported() async throws {
        client = SibAppClient(secret: "test", applicationID: "1", packageID: "2", session: session)
        let purchase = "{\"id\":3,\"target\":{\"application\":{\"id\":1},\"package\":{\"id\":2}}}"
        StubProtocol.respond = { request in
            if request.url!.path.contains("by_phone_number") { return (200, "{\"list\":[\(purchase)],\"meta\":{\"has_next\":false}}") }
            if request.url!.path.hasSuffix("/validate") { return (200, purchase) }
            return (200, "{\"start\":\"2026-01-01T00:00:00Z\",\"end\":\"2026-02-01T00:00:00Z\",\"target\":{\"application\":{\"id\":1}}}")
        }
        let e = try await client.restore(phone: "09123456789", at: now)
        XCTAssertEqual(e?.packageID, "2")
    }
    func testAnnualAndMonthlyPackagesAreBothRestorable() async throws {
        client = SibAppClient(secret: "test-key", applicationID: "app", packageIDs: ["monthly", "annual"], session: session)
        let annual = purchase.replacingOccurrences(of: "monthly", with: "annual")
        install(validation: annual, page: "{\"list\":[\(annual)],\"meta\":{\"has_next\":false}}")
        let entitlement = try await client.restore(phone: "09123456789", at: now)
        XCTAssertEqual(entitlement?.packageID, "annual")
    }
    func testValidationCannotSwitchBetweenTwoAllowedPackages() async throws {
        client = SibAppClient(secret: "test-key", applicationID: "app", packageIDs: ["monthly", "annual"], session: session)
        install(validation: purchase.replacingOccurrences(of: "monthly", with: "annual"))
        do {
            _ = try await client.restore(phone: "09123456789", at: now)
            XCTFail("Validation must match the package in the purchase list")
        } catch { XCTAssertEqual(error as? SibAppError, .invalidPurchase) }
    }

    func testOffsetAndTehranDatesAgree() {
        XCTAssertEqual(SibAppClient.parseDate("2026-01-15T03:30:00"), SibAppClient.parseDate("2026-01-15T00:00:00Z"))
        XCTAssertNotNil(SibAppClient.parseDate("2026-01-15T00:00:00.123Z"))
        XCTAssertNil(SibAppClient.parseDate("garbage"))
    }

    func testPackagesKeepOnlyConfiguredEnabledPackagesWithPrices() async throws {
        client = SibAppClient(secret: "test-key", applicationID: "app", packageIDs: ["monthly", "annual"], session: session)
        StubProtocol.respond = { request in
            XCTAssertTrue(request.url!.path.hasSuffix("/application/app/package"))
            return (200, """
            {"list":[{"id":"annual","price":999000,"length":360,"is_enable":true,"show_in_app":true},
                     {"id":"monthly","price":99000,"length":30,"is_enable":true,"show_in_app":false},
                     {"id":"other","price":1,"length":30,"is_enable":true},
                     {"id":"annual-old","price":5,"length":360,"is_enable":false}],"meta":{"has_next":false}}
            """)
        }
        let packages = try await client.packages()
        XCTAssertEqual(packages.map(\.id), ["annual", "monthly"])
        XCTAssertEqual(packages[0].priceToman, 999000)
        // 999,000 vs 12 x 99,000 = 1,188,000 -> 15.9% saving, shown as 15.
        XCTAssertEqual(packages[0].savingPercent(comparedTo: packages[1]), 15)
    }
}
