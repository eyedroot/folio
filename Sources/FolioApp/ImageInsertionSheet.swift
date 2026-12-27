import FolioCore
import FolioStrings
import SwiftUI

struct ImageInsertionSheet: View {
  let model: Workspace
  let insertion: AttachmentInsertion
  @State private var address = ""
  @FocusState private var focused: Bool

  var body: some View {
    let valid = RemoteImageTarget.imageMarkdown(address) != nil
    VStack(alignment: .leading, spacing: 16) {
      Text(L("Insert Image")).font(.headline)
      VStack(alignment: .leading, spacing: 6) {
        Text(L("Image URL"))
        TextField(L("Image URL"), text: $address, prompt: Text(verbatim: "https://…"))
          .labelsHidden().textFieldStyle(.roundedBorder).focused($focused)
          .accessibilityIdentifier("image-url")
          .onSubmit(insert)
        if !address.isEmpty && !valid {
          Label(L("Enter an HTTPS image URL."), systemImage: "exclamationmark.circle")
            .font(.callout).foregroundStyle(.secondary)
        } else if !model.preferences.loadRemoteImages {
          Text(L("External images are turned off")).font(.callout).foregroundStyle(.secondary)
        }
      }
      HStack {
        Button {
          model.chooseImageFile(at: insertion)
        } label: {
          Label(L("Choose File…"), systemImage: "folder")
        }
        Spacer()
        Button(L("Cancel")) { model.imageInsertion = nil }.keyboardShortcut(.cancelAction)
        Button(L("Insert"), action: insert)
          .keyboardShortcut(.defaultAction).disabled(!valid)
      }
    }
    .padding(22).frame(width: 440)
    .tint(model.preferences.tint)
    .onAppear { focused = true }
  }

  private func insert() {
    guard model.imageInsertion?.id == insertion.id,
      let markdown = RemoteImageTarget.imageMarkdown(address)
    else { return }
    model.imageInsertion = nil
    _ = insertion.insert([markdown], in: model)
  }
}
