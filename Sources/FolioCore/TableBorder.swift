import Foundation

public enum TableBorderColor: Hashable, Sendable {
  case ink
  case palette(TableFill)
  case rgb(UInt32)

  var valid: Bool {
    if case .rgb(let value) = self { return value <= 0xFFFFFF }
    return true
  }
}

extension TableBorderColor: Codable {
  public init(from decoder: Decoder) throws {
    let text = try decoder.singleValueContainer().decode(String.self)
    if text == "ink" {
      self = .ink
    } else if let color = TableFill(rawValue: text) {
      self = .palette(color)
    } else if text.utf8.count == 7, text.hasPrefix("#"),
      text.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }),
      let value = UInt32(text.dropFirst(), radix: 16)
    {
      self = .rgb(value)
    } else {
      throw DecodingError.dataCorruptedError(
        in: try decoder.singleValueContainer(), debugDescription: "Invalid table border color")
    }
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .ink: try container.encode("ink")
    case .palette(let color): try container.encode(color.rawValue)
    case .rgb(let value):
      guard valid else {
        throw EncodingError.invalidValue(
          value, .init(codingPath: encoder.codingPath, debugDescription: "Invalid RGB color"))
      }
      try container.encode(String(format: "#%06X", value))
    }
  }
}

public struct TableBorder: Hashable, Sendable {
  public var color: TableBorderColor? {
    didSet { if color?.valid == false { color = nil } }
  }
  public var width: Double? {
    didSet { if let width, !Self.validWidth(width) { self.width = nil } }
  }

  public init(color: TableBorderColor? = nil, width: Double? = nil) {
    self.color = color?.valid == true ? color : nil
    self.width = width.flatMap { Self.validWidth($0) ? $0 : nil }
  }

  private static func validWidth(_ width: Double) -> Bool {
    width.isFinite && (width == 0 || (0.5...6).contains(width))
  }
}

extension TableBorder: Codable {
  private struct Key: CodingKey {
    let stringValue: String
    init?(stringValue: String) { self.stringValue = stringValue }
    var intValue: Int? { nil }
    init?(intValue: Int) { return nil }
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: Key.self)
    guard Set(container.allKeys.map(\.stringValue)).isSubset(of: ["color", "width"]) else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Unknown table border property"))
    }
    let color = try container.decodeIfPresent(
      TableBorderColor.self, forKey: Key(stringValue: "color")!)
    let width = try container.decodeIfPresent(Double.self, forKey: Key(stringValue: "width")!)
    guard color != nil || width != nil, width.map(Self.validWidth) != false else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Invalid table border"))
    }
    self.init(color: color, width: width)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: Key.self)
    try container.encodeIfPresent(color, forKey: Key(stringValue: "color")!)
    try container.encodeIfPresent(width, forKey: Key(stringValue: "width")!)
  }
}
