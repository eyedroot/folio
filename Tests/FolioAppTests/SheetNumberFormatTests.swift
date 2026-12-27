import FolioSheets
import FolioStrings
import Foundation
import XCTest

@testable import FolioApp

final class SheetNumberFormatTests: XCTestCase {
  func testDateSerialsRespectThe1900LeapYearAndUseTheSelectedLocale() {
    let english = Locale(identifier: "en_US")
    let british = Locale(identifier: "en_GB")
    func date(_ serial: Double, locale: Locale = Locale(identifier: "en_US")) -> String {
      SheetDateFormat.display(serial, format: .date, locale: locale)
    }
    XCTAssertEqual(date(1), "1/1/00")
    XCTAssertEqual(date(59), "2/28/00")
    XCTAssertEqual(date(60), "1900-02-29")
    XCTAssertEqual(
      SheetDateFormat.display(60.5, format: .dateTime, locale: english).replacingOccurrences(
        of: "\u{202F}", with: " "), "1900-02-29 12:00 PM")
    XCTAssertEqual(date(61), "3/1/00")
    XCTAssertEqual(date(0), "1900-01-00")
    XCTAssertEqual(date(45292, locale: british), "01/01/2024")
    XCTAssertEqual(date(-1), "#####")
    XCTAssertEqual(date(2_958_466), "#####")
    XCTAssertEqual(date(.infinity), "#####")
    XCTAssertEqual(
      SheetDateFormat.display(1.5, format: .time, locale: english).replacingOccurrences(
        of: "\u{202F}", with: " "), "12:00:00 PM")
    XCTAssertEqual(
      SheetDateFormat.display(45292.5, format: .dateTime, locale: english).replacingOccurrences(
        of: "\u{202F}", with: " "), "1/1/24, 12:00 PM")
  }

  @MainActor func testSelectedNumberFormatChangesDisplayWithoutChangingTheValue() {
    let current = Language.current
    defer { Language.use(current) }
    Language.use("en")
    var format = SheetFormat()
    format.number = .integer
    XCTAssertEqual(format.display(.number(1234.6)), "1,235")
    XCTAssertEqual(format.display(.number(2.5)), "3")
    XCTAssertEqual(format.display(.number(-2.5)), "-3")
    format.number = .scientific
    XCTAssertEqual(format.display(.number(1234)), "1.23E+03")
    XCTAssertEqual(format.display(.text("1234")), "1234")
    XCTAssertEqual(format.display(.error("#DIV/0!")), "#DIV/0!")
  }
}
