import Foundation
import Testing

@testable import FolioStrings

@Suite(.serialized) struct LanguageTests {
  @Test func theLanguageOfTheMacDecidesAndEnglishIsTheFallback() {
    #expect(Language.match(["ko-KR", "en-US"]) == "ko")
    #expect(Language.match(["zh-Hant-TW"]) == "zh-Hant")
    #expect(Language.match(["zh-HK"]) == "zh-Hant")
    #expect(Language.match(["zh-CN"]) == "zh-Hans")
    #expect(Language.match(["pt-BR"]) == "pt-BR")
    #expect(Language.match(["no-NO"]) == "nb")
    #expect(Language.match(["ar-SA"]) == "en")
    #expect(Language.match(["ar-SA", "fr-CA"]) == "fr")
    #expect(Language.match([]) == "en")
  }

  @Test func everyLanguageHasATableAndAName() {
    var names = Set<String>()
    for code in Language.codes {
      #expect(names.insert(Language.name(code)).inserted, "\(code)")
      if code != "en" { #expect(Language.strings(code).count > 400, "\(code)") }
    }
  }

  @Test func translationsPlaceValuesAndKeepBracesInThem() {
    defer { Language.use(nil) }
    let name = "{2} 50%"
    Language.use("en")
    #expect(L("Open note \(name)") == "Open note {2} 50%")
    #expect(L("A sentence without a translation: \(1)") == "A sentence without a translation: 1")
    Language.use("ko")
    #expect(L("Cancel") == "취소")
    #expect(L("Open note \(name)") == "{2} 50% 메모 열기")
    #expect(L("A sentence without a translation: \(1)") == "A sentence without a translation: 1")
    #expect(Language.locale.language.languageCode == "ko")
    Language.use("xx")
    #expect(Language.codes.contains(Language.current))
  }
}
