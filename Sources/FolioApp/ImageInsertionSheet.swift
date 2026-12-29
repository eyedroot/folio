import FolioCore
import FolioStrings
import SwiftUI

struct ImageInsertionSheet: View {
  let model: Workspace
  let insertion: AttachmentInsertion
  @Environment(\.remoteImageLoader) private var loader
  @State private var address = ""
  @State private var saveToVault = false
  @State private var download: Task<Void, Never>?
  @State private var failure: String?
  @FocusState private var focused: Bool

  var body: some View {
    let valid = RemoteImageTarget.imageMarkdown(address) != nil
    VStack(alignment: .leading, spacing: 16) {
      Text(L("Insert Image")).interfaceFont(.headline)
      VStack(alignment: .leading, spacing: 6) {
        Text(L("Image URL"))
        TextField(L("Image URL"), text: $address, prompt: Text(verbatim: "https://…"))
          .labelsHidden().textFieldStyle(.roundedBorder).focused($focused)
          .accessibilityIdentifier("image-url")
          .disabled(download != nil)
          .onChange(of: address) { failure = nil }
          .onSubmit(insert)
      }
      VStack(alignment: .leading, spacing: 6) {
        Picker(L("Image URL"), selection: $saveToVault) {
          Text(L("Insert Link Only")).tag(false)
          Text(L("Save to Vault")).tag(true)
        }
        .pickerStyle(.segmented).labelsHidden()
        .accessibilityIdentifier("image-storage")
        .disabled(download != nil)
        .onChange(of: saveToVault) { failure = nil }
        feedback(valid: valid)
          .interfaceFont(.callout).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        Button {
          model.chooseImageFile(at: insertion)
        } label: {
          Label(L("Choose File…"), systemImage: "folder")
        }.disabled(download != nil)
        Spacer()
        Button(L("Cancel")) {
          download?.cancel()
          model.imageInsertion = nil
        }.keyboardShortcut(.cancelAction)
        Button(failure == nil ? L("Insert") : L("Retry"), action: insert)
          .keyboardShortcut(.defaultAction).disabled(!valid || download != nil)
      }
    }
    .padding(22).frame(width: 440)
    .tint(model.preferences.tint)
    .onAppear {
      saveToVault = model.preferences.saveImageURLsToVault
      focused = true
    }
    .onChange(of: download != nil) { _, active in
      if !active && failure != nil { focused = true }
    }
    .onDisappear { download?.cancel() }
  }

  @ViewBuilder private func feedback(valid: Bool) -> some View {
    if download != nil {
      HStack(spacing: 6) {
        ProgressView().controlSize(.small)
        Text(L("Downloading image…"))
      }
    } else if let failure {
      Label(failure, systemImage: "exclamationmark.circle")
    } else if !address.isEmpty && !valid {
      Label(L("Enter an HTTPS image URL."), systemImage: "exclamationmark.circle")
    } else if saveToVault {
      Text(L("Save a copy to view the image offline."))
    } else if !model.preferences.loadRemoteImages {
      Text(L("External images are turned off"))
    } else {
      Text(L("Folio loads the image from its original site."))
    }
  }

  private func insert() {
    guard download == nil, model.imageInsertion?.id == insertion.id,
      let markdown = RemoteImageTarget.imageMarkdown(address)
    else { return }
    guard saveToVault else {
      if insertion.insert([markdown], in: model) {
        model.preferences.saveImageURLsToVault = false
      }
      model.imageInsertion = nil
      return
    }
    guard let url = RemoteImageTarget(address.trimmingCharacters(in: .whitespacesAndNewlines))?.url
    else { return }
    focused = false
    failure = nil
    download = Task {
      defer { download = nil }
      do {
        try await insertion.saveImage(url, using: loader, in: model)
        model.preferences.saveImageURLsToVault = true
      } catch is CancellationError {
      } catch {
        guard !Task.isCancelled else { return }
        failure = imageSaveMessage(for: error)
        return
      }
      if model.imageInsertion?.id == insertion.id { model.imageInsertion = nil }
    }
  }
}
