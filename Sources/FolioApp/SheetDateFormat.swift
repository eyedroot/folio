import FolioSheets
import Foundation

enum SheetDateFormat {
  static func display(_ serial: Double, format: SheetFormat.Number, locale: Locale) -> String {
    guard serial.isFinite, serial >= 0 else { return "#####" }
    let isTime = format == .time
    guard isTime || serial < 2_958_466 else { return "#####" }
    let precision: Double = format == .dateTime ? 60 : 1
    let seconds =
      ((serial.truncatingRemainder(dividingBy: 1) * 86_400) / precision).rounded() * precision
    let carry = seconds >= 86_400 ? 1.0 : 0.0
    let day = floor(serial) + (format == .date ? 0 : carry)
    guard isTime || day <= 2_958_465 else { return "#####" }
    let timeSeconds = carry == 1 ? 0 : seconds
    let dateFormatter = formatter(format, locale: locale)
    if isTime {
      return dateFormatter.string(from: Date(timeIntervalSince1970: timeSeconds))
    }
    if day == 0 || day == 60 {
      let special = day == 0 ? "1900-01-00" : "1900-02-29"
      if format == .date { return special }
      let time = formatter(.time, locale: locale, shortTime: true).string(
        from: Date(timeIntervalSince1970: timeSeconds))
      return special + " " + time
    }
    let elapsedDays = day - 1 - (day > 60 ? 1 : 0)
    let instant = Date(timeIntervalSince1970: -2_208_988_800 + elapsedDays * 86_400 + timeSeconds)
    return dateFormatter.string(from: instant)
  }

  private static func formatter(
    _ format: SheetFormat.Number, locale: Locale, shortTime: Bool = false
  ) -> DateFormatter {
    let key = "Folio.SheetDateFormat.\(format.rawValue).\(locale.identifier).\(shortTime)"
    if let cached = Thread.current.threadDictionary[key] as? DateFormatter { return cached }
    let result = DateFormatter()
    result.locale = locale
    result.calendar = Calendar(identifier: .gregorian)
    result.timeZone = TimeZone(secondsFromGMT: 0)
    switch format {
    case .date:
      result.dateStyle = .short
    case .time:
      result.timeStyle = shortTime ? .short : .medium
    case .dateTime:
      result.dateStyle = .short
      result.timeStyle = .short
    default: break
    }
    Thread.current.threadDictionary[key] = result
    return result
  }
}
