import XCTest
@testable import MetroDomain
final class JourneyLinkTests: XCTestCase {
    func testShareLinkRoundTripPreservesStopsAndSpecialCharacters() throws {
        let link = JourneyLink(networkID: "tehran-metro", origin: "A & B", destination: "امام خمینی", via: "C", stopoverMinutes: 25, mode: .fewestStops)
        XCTAssertEqual(JourneyLink(url: try XCTUnwrap(link.url)), link)
    }
    func testMalformedAndAmbiguousLinksRejected() throws {
        for text in ["metro://journey?network=tehran-metro&from=A&from=B&to=C", "metro://journey?network=../evil&from=A&to=B", "metro://journey?network=t&from=A&to=B&pause=-1", "metro://journey?network=t&from=A&to=B&mode=evil", "metro://sibapp?network=t&from=A&to=B", "https://journey?network=t&from=A&to=B", "metro://journey/evil?network=t&from=A&to=B"] {
            XCTAssertNil(JourneyLink(url: try XCTUnwrap(URL(string: text))), text)
        }
    }
}
