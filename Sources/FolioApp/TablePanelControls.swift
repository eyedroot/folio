import SwiftUI

struct TablePanelButton<Icon: View>: View {
  let title: String
  let tint: Color
  var selected = false
  var role: ButtonRole?
  let action: () -> Void
  @ViewBuilder let icon: Icon

  var body: some View {
    Button(role: role, action: action) {
      HStack(spacing: 8) {
        icon.frame(width: 30).accessibilityHidden(true)
        Text(title)
          .font(.system(size: 12, weight: selected ? .semibold : .regular))
          .fixedSize(horizontal: false, vertical: true)
          .multilineTextAlignment(.leading)
      }
      .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
      .padding(.horizontal, 9)
      .background(
        selected ? tint.opacity(0.14) : Color.primary.opacity(0.04),
        in: RoundedRectangle(cornerRadius: 7)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain).help(title).accessibilityLabel(title)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct TableColorButton: View {
  let title: String
  let color: Color?
  let emptySymbol: String
  let tint: Color
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      ZStack {
        if let color {
          Circle().fill(color).frame(width: 18, height: 18)
        } else {
          Image(systemName: emptySymbol).font(.system(size: 13))
        }
        if selected { Circle().strokeBorder(tint, lineWidth: 2) }
      }.frame(width: 24, height: 24).contentShape(Circle())
    }
    .buttonStyle(.plain).help(title).accessibilityLabel(title)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
