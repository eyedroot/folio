import AppKit
import FolioStrings
import SwiftUI

struct FolderAppearance: Codable, Equatable, Sendable {
  var symbol: String = "folder"
  var colorID: String? = nil

  @MainActor func tint(_ preferences: Preferences) -> NSColor {
    Self.colors.first { $0.id == colorID }?.color ?? preferences.accent
  }

  @MainActor static var colors: [Swatch] {
    Preferences.accents.filter { $0.id != "시스템" }
  }
}

struct FolderSymbol: Identifiable {
  let id: String
  let name: String
  static let vault = "square.stack.3d.up"

  static var all: [FolderSymbol] {
    [
      .init(id: "folder", name: L("Folder")),
      .init(id: "star", name: L("Star")),
      .init(id: "heart", name: L("Heart")),
      .init(id: "house", name: L("Home")),
      .init(id: "briefcase", name: L("Work")),
      .init(id: "book", name: L("Book")),
      .init(id: "doc.text", name: L("Document")),
      .init(id: "bookmark", name: L("Bookmark")),
      .init(id: "tag", name: L("Tag")),
      .init(id: "calendar", name: L("Calendar")),
      .init(id: "clock", name: L("Clock")),
      .init(id: "person", name: L("Person")),
      .init(id: "person.2", name: L("People")),
      .init(id: "music.note", name: L("Music")),
      .init(id: "photo", name: L("Photo")),
      .init(id: "camera", name: L("Camera")),
      .init(id: "film", name: L("Film")),
      .init(id: "globe", name: L("Globe")),
      .init(id: "airplane", name: L("Airplane")),
      .init(id: "car", name: L("Car")),
      .init(id: "gift", name: L("Gift")),
      .init(id: "leaf", name: L("Leaf")),
      .init(id: "sun.max", name: L("Sun")),
      .init(id: "moon", name: L("Moon")),
      .init(id: "cloud", name: L("Cloud")),
      .init(id: "bolt", name: L("Bolt")),
      .init(id: "flame", name: L("Flame")),
      .init(id: "flag", name: L("Flag")),
      .init(id: "pin", name: L("Pin")),
      .init(id: "lock", name: L("Lock")),
      .init(id: "key", name: L("Key")),
      .init(id: "gearshape", name: L("Gear")),
      .init(id: "lightbulb", name: L("Light bulb")),
      .init(id: "graduationcap", name: L("Education")),
      .init(id: "terminal", name: L("Terminal")),
      .init(id: "chevron.left.forwardslash.chevron.right", name: L("Code")),
    ]
  }

  static func matching(_ query: String) -> [FolderSymbol] {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !term.isEmpty else { return all }
    return all.filter {
      $0.name.localizedStandardContains(term) || $0.id.localizedStandardContains(term)
    }
  }
}

struct FolderAppearancePicker: View {
  @Binding var appearance: FolderAppearance
  let preferences: Preferences
  @State private var search = ""

  private let columns = Array(repeating: GridItem(.fixed(32), spacing: 2), count: 8)

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(L("Icon")).font(.headline)
        Spacer()
        Button(L("Reset")) { appearance = FolderAppearance() }
          .buttonStyle(.plain).foregroundStyle(.secondary)
      }
      TextField(L("Search icons"), text: $search)
        .textFieldStyle(.roundedBorder)
      HStack(spacing: 2) {
        ForEach(FolderAppearance.colors) { color in
          colorButton(color.id, name: L(color.name), tint: color.color)
        }
      }.accessibilityElement(children: .contain).accessibilityLabel(L("Color"))
      ScrollView {
        LazyVGrid(columns: columns, spacing: 2) {
          ForEach(FolderSymbol.matching(search)) { symbol in
            Button {
              appearance.symbol = symbol.id
            } label: {
              Image(systemName: symbol.id)
                .font(.system(size: 16))
                .frame(width: 32, height: 32)
                .background(
                  appearance.symbol == symbol.id
                    ? Color(nsColor: appearance.tint(preferences))
                      .opacity(0.18) : .clear,
                  in: RoundedRectangle(cornerRadius: 6)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(appearance.symbol == symbol.id ? .isSelected : [])
            .help(symbol.name)
            .accessibilityLabel(symbol.name)
          }
        }
      }
      .frame(height: 176)
    }
    .padding(14)
    .frame(width: 300)
  }

  private func colorButton(_ id: String, name: String, tint: NSColor) -> some View {
    Button {
      appearance.colorID = id
    } label: {
      Circle()
        .fill(Color(nsColor: tint))
        .frame(width: 22, height: 22)
        .overlay {
          if (appearance.colorID ?? preferences.accentID) == id {
            Image(systemName: "checkmark")
              .font(.system(size: 10, weight: .bold))
              .foregroundStyle(.white)
          }
        }
        .frame(width: 32, height: 28)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(name)
    .accessibilityLabel(name)
  }
}
