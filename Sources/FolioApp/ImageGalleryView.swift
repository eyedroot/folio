import AppKit
import FolioStrings
import SwiftUI

struct ImageGallery: Equatable {
  let urls: [URL]
  private(set) var index: Int

  init(urls: [URL], showing url: URL) {
    let known = urls.firstIndex { $0.standardizedFileURL == url.standardizedFileURL }
    self.urls = known == nil ? [url] : urls
    index = known ?? 0
  }

  var current: URL { urls[index] }

  mutating func move(_ delta: Int) { show(index + delta) }

  mutating func show(_ next: Int) {
    if urls.indices.contains(next) { index = next }
  }
}

/// Covers the window; a click anywhere outside the image and the controls closes it.
struct ImageGalleryView: View {
  let model: Workspace
  let gallery: ImageGallery
  @State private var zoom = 1.0
  @State private var offset = CGSize.zero
  @GestureState private var pinch = 1.0
  @GestureState private var drag = CGSize.zero

  var body: some View {
    ZStack {
      Rectangle().fill(.ultraThinMaterial)
        .overlay(Color.black.opacity(0.84))
        .contentShape(Rectangle()).onTapGesture(perform: close)
        .accessibilityLabel(L("Close image viewer")).accessibilityAddTraits(.isButton)
      VStack(spacing: 14) {
        picture.frame(maxWidth: .infinity, maxHeight: .infinity)
        if gallery.urls.count > 1 { thumbnails }
      }
      .padding(.horizontal, gallery.urls.count > 1 ? 76 : 40).padding(.top, 64)
      .padding(.bottom, 20)
      if gallery.urls.count > 1 {
        HStack {
          arrow("chevron.left", L("Previous image"), -1)
          Spacer()
          arrow("chevron.right", L("Next image"), 1)
        }.padding(.horizontal, 18)
      }
      header.frame(maxHeight: .infinity, alignment: .top)
    }
    .environment(\.colorScheme, .dark)
    .ignoresSafeArea()
    .accessibilityAddTraits(.isModal)
    .onChange(of: gallery.current) {
      zoom = 1
      offset = .zero
    }
  }

  private var picture: some View {
    AttachmentImage(url: gallery.current, maxPixels: 2400)
      .id(gallery.current)
      .clipShape(RoundedRectangle(cornerRadius: 6))
      .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
      .contentShape(Rectangle())
      .scaleEffect(zoom * pinch)
      .offset(x: offset.width + drag.width, y: offset.height + drag.height)
      .onTapGesture(count: 2) {
        withAnimation(.easeOut(duration: 0.18)) {
          zoom = zoom > 1 ? 1 : 2
          offset = .zero
        }
      }
      .gesture(
        MagnifyGesture().updating($pinch) { value, state, _ in state = value.magnification }
          .onEnded { value in
            zoom = min(6, max(1, zoom * value.magnification))
            if zoom == 1 { offset = .zero }
          }
      )
      .simultaneousGesture(
        DragGesture().updating($drag) { value, state, _ in
          if zoom > 1 { state = value.translation }
        }.onEnded { value in
          guard zoom > 1 else { return }
          offset.width += value.translation.width
          offset.height += value.translation.height
        })
  }

  private var header: some View {
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Text(gallery.current.lastPathComponent).font(.system(size: 13, weight: .semibold))
          .lineLimit(1).truncationMode(.middle)
        if gallery.urls.count > 1 {
          Text("\(gallery.index + 1) / \(gallery.urls.count)").font(.system(size: 11))
            .monospacedDigit().foregroundStyle(.secondary)
        }
      }
      Spacer(minLength: 20)
      control("folder", L("Show in Finder")) {
        NSWorkspace.shared.activateFileViewerSelecting([gallery.current])
      }
      control("arrow.up.right.square", L("Open in Default App")) {
        NSWorkspace.shared.open(gallery.current)
      }
      control("xmark", L("Close (Esc)"), action: close)
    }
    .foregroundStyle(.white)
    .padding(.leading, 90).padding(.trailing, 16).padding(.top, 10)
  }

  private var thumbnails: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        LazyHStack(spacing: 8) {
          ForEach(Array(gallery.urls.enumerated()), id: \.element) { index, url in
            Button {
              model.gallery?.show(index)
            } label: {
              AttachmentImage(url: url, maxPixels: 160).frame(width: 64, height: 48)
                .background(.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay {
                  RoundedRectangle(cornerRadius: 6).strokeBorder(
                    .white.opacity(index == gallery.index ? 0.95 : 0), lineWidth: 2)
                }
                .opacity(index == gallery.index ? 1 : 0.6).contentShape(Rectangle())
            }.buttonStyle(.plain).help(url.lastPathComponent)
              .accessibilityLabel(url.lastPathComponent)
              .accessibilityAddTraits(index == gallery.index ? .isSelected : [])
          }
        }
      }
      .scrollIndicators(.never)
      .frame(maxWidth: Double(gallery.urls.count) * 72 - 8).frame(height: 48)
      .onChange(of: gallery.current, initial: true) { _, url in
        proxy.scrollTo(url, anchor: .center)
      }
    }
  }

  private func arrow(_ symbol: String, _ label: String, _ delta: Int) -> some View {
    control(symbol, label) { model.gallery?.move(delta) }
      .disabled(!gallery.urls.indices.contains(gallery.index + delta))
      .opacity(gallery.urls.indices.contains(gallery.index + delta) ? 1 : 0.25)
  }

  private func control(_ symbol: String, _ label: String, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
        .foregroundStyle(.white).frame(width: 36, height: 36)
        .background(.white.opacity(0.14), in: Circle()).contentShape(Circle())
    }.buttonStyle(.plain).help(label).accessibilityLabel(label)
  }

  private func close() { model.gallery = nil }
}
