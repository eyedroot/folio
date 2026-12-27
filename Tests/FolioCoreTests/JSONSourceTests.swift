import Foundation
import XCTest

@testable import FolioCore

final class JSONSourceTests: XCTestCase {
  func testUTF16TokensAndPhysicalLines() {
    let source = JSONSource(
      "{\r\n\"𠀀\\\"key\" \t: \"x\\/y\",\r\"n\":-1.20e+3,\n\"b\":true,\"z\":null}\n")
    let text = source.text as NSString
    let values = source.tokens(in: NSRange(location: 0, length: text.length)).map {
      text.substring(with: $0.range)
    }
    XCTAssertEqual(
      values,
      [
        "{", "\"𠀀\\\"key\"", ":", "\"x\\/y\"", ",", "\"n\"", ":", "-1.20e+3", ",", "\"b\"", ":",
        "true", ",", "\"z\"", ":", "null", "}",
      ])
    let tokens = source.tokens(in: NSRange(location: 0, length: text.length))
    XCTAssertEqual(tokens[1].kind, .key)
    XCTAssertEqual(tokens[3].kind, .string)
    XCTAssertEqual(tokens[7].kind, .number)
    XCTAssertEqual(tokens[11].kind, .boolean)
    XCTAssertEqual(tokens[15].kind, .null)
    XCTAssertEqual(source.lineStarts, [0, 3, 24, 38, text.length])
  }

  func testFormatPreservesLiteralsOrderAndDuplicateKeys() {
    let source = JSONSource(#" {"z":-0.0e+02,"z":"a\/b","a":[true,null,{}]} "#)
    let expected =
      "{\n  \"z\": -0.0e+02,\n  \"z\": \"a\\/b\",\n  \"a\": [\n    true,\n    null,\n    {}\n  ]\n}"
    XCTAssertEqual(source.formatted()?.text, expected)
    XCTAssertEqual(source.formatted()?.formatted()?.text, expected)
  }

  func testIncompleteInputPreservesTextAndTracksLinesInsideString() {
    let text = "{\n\"unterminated\r\n𠀀"
    let source = JSONSource(text)
    XCTAssertEqual(source.text, text)
    XCTAssertEqual(source.lineStarts, [0, 2, 17])
    XCTAssertNil(source.formatted())
    XCTAssertNil(JSONSource("{\"a\": 1,}").formatted())
    XCTAssertNil(JSONSource(" ").formatted())
  }

  func testFormattingFragmentsEmptyContainersAndLimits() {
    XCTAssertEqual(JSONSource(" 123 ").formatted()?.text, "123")
    XCTAssertEqual(JSONSource("[ {}, [] ]").formatted()?.text, "[\n  {},\n  []\n]")
    XCTAssertNil(
      JSONSource(String(repeating: "[", count: 129) + "0" + String(repeating: "]", count: 129))
        .formatted())
    XCTAssertNil(JSONSource("\"" + String(repeating: "a", count: 4_194_304) + "\"").formatted())
  }

  func testVisibleRangeAcrossLongString() {
    let text = "[\"" + String(repeating: "x", count: 20_000) + "\",true]"
    let source = JSONSource(text)
    let tokens = source.tokens(in: NSRange(location: 12_000, length: 10))
    XCTAssertEqual(tokens.count, 1)
    XCTAssertEqual(tokens.first?.kind, .string)
    XCTAssertEqual(tokens.first?.range, NSRange(location: 1, length: 20_002))
    XCTAssertEqual(source.isValid, true)
  }

  func testStrictValidationRejectsMalformedValues() {
    for text in ["[1,]", "{\"a\": 1,}", "{]", "01", "1.", "1e", "\"\\q\""] {
      let source = JSONSource(text)
      XCTAssertEqual(source.isValid, false, text)
      XCTAssertNil(source.formatted(), text)
    }
  }

}
