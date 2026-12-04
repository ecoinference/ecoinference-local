import XCTest
// No `@testable import` — SmsURL.swift is compiled directly into this
// standalone test bundle (no host app), same pattern as ToolResultTests.

final class SmsURLTests: XCTestCase {

    func testBodyEncodesQuerySeparators() throws {
        let s = try XCTUnwrap(SmsURL.string(to: "+15551234567", message: "Fish & chips + peas? a=b #1"))
        XCTAssertEqual(s, "sms:+15551234567&body=Fish%20%26%20chips%20%2B%20peas%3F%20a%3Db%20%231")
        // Exactly one unencoded '&' — the body separator.
        XCTAssertEqual(s.filter { $0 == "&" }.count, 1)
        XCTAssertNotNil(URL(string: s))
    }

    func testNumberSeparatorsDropped() {
        XCTAssertEqual(SmsURL.string(to: "(555) 123-4567", message: "hi"), "sms:5551234567&body=hi")
    }

    func testUnicodeAndNewlinesRoundTrip() throws {
        let msg = "Running late 😅\nSee you at 6 — café?"
        let s = try XCTUnwrap(SmsURL.string(to: "5551234567", message: msg))
        let body = try XCTUnwrap(s.components(separatedBy: "&body=").last?.removingPercentEncoding)
        XCTAssertEqual(body, msg)
    }

    func testEmptyNumberRejected() {
        XCTAssertNil(SmsURL.string(to: " - ", message: "hi"))
    }
}
