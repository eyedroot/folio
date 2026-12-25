import FolioCore
import FolioStrings
import SwiftUI

struct LibraryView: View {
  @Bindable var model: Workspace
  @State private var folderName = ""
  @State private var workbookName = ""

  var body: some View {
    ZStack {
      if model.session == nil { welcome } else { splitView }
      if let mode = model.search {
        Color.black.opacity(0.12).ignoresSafeArea().onTapGesture { model.search = nil }
        Group {
          if mode == .folders {
            FolderPanel(model: model)
          } else {
            SearchPanel(model: model, mode: mode)
          }
        }.id(mode)
          .frame(maxHeight: .infinity, alignment: .top).padding(.top, 85).padding(.bottom, 24)
      }
      if let gallery = model.gallery {
        ImageGalleryView(model: model, gallery: gallery).transition(.opacity)
      }
    }
    .frame(minWidth: 840, minHeight: 540)
    .background(Color(nsColor: .textBackgroundColor))
    .tint(model.preferences.tint)
    .ignoresSafeArea()
    .sheet(item: $model.historyRequest) { request in
      NoteHistoryView(
        model: model, session: request.session, path: request.path, documentID: request.id)
    }
    .sheet(isPresented: $model.showComparison) { ComparisonView(model: model) }
    .sheet(item: $model.readOnlyPreview) { preview in
      VStack(alignment: .leading, spacing: 12) {
        Label(preview.path, systemImage: "lock").font(.headline)
        Text(
          L("This document is not UTF-8, so it is read only. Some characters may look different.")
        )
        .foregroundStyle(.secondary)
        ScrollView {
          Text(preview.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(14).background(.background, in: RoundedRectangle(cornerRadius: 10))
        HStack {
          Spacer()
          Button(L("Close")) { model.readOnlyPreview = nil }.keyboardShortcut(.cancelAction)
        }
      }.frame(width: 610, height: 425).padding(22)
    }
    .sheet(item: $model.linkChoice) { choice in
      VStack(alignment: .leading, spacing: 12) {
        Text(L("Choose the Linked Note")).font(.title2.bold())
        ScrollView {
          VStack(alignment: .leading) {
            ForEach(choice.paths, id: \.self) { path in
              Button(path) {
                model.linkChoice = nil
                Task {
                  await model.select(path, fragment: NoteResolver.split(choice.target).fragment)
                }
              }.buttonStyle(.link)
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
        Button(L("Cancel")) { model.linkChoice = nil }.keyboardShortcut(.cancelAction)
      }.frame(width: 430, height: 270).padding(24)
    }
    .alert(
      "Folio",
      isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })
    ) {
      Button(L("OK")) { model.notice = nil }
    } message: {
      Text(model.notice ?? "")
    }
    .confirmationDialog(
      L("Close the vault and erase its index and lists on this Mac?"),
      isPresented: $model.confirmForget
    ) {
      Button(L("Close Vault and Erase Local Index"), role: .destructive) {
        Task { await model.disconnect(forget: true) }
      }
      Button(L("Cancel"), role: .cancel) {}
    } message: {
      Text(
        L(
          "This erases the search index, recent notes and pins. Your Markdown files and attachments stay as they are. Disconnect agents separately."
        ))
    }
    .alert(L("New Spreadsheet"), isPresented: $model.showWorkbookName) {
      TextField(L("Spreadsheet name"), text: $workbookName)
      Button(L("Cancel"), role: .cancel) { workbookName = "" }
      Button(L("Create"), action: createWorkbook)
        .disabled(workbookName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    } message: {
      Text(
        L(
          "Saved as an Excel workbook (.xlsx).\nLocation: \(model.filter.path.isEmpty ? model.name : model.filter.path)"
        )
      )
    }
    .alert(L("New Folder"), isPresented: $model.newFolder) {
      TextField(L("Folder name"), text: $folderName)
      Button(L("Cancel"), role: .cancel) { folderName = "" }
      Button(L("Create")) {
        let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
        folderName = ""
        Task { await model.addFolder(name) }
      }.disabled(folderName.isEmpty)
    } message: {
      Text(L("Location: \(model.filter.path.isEmpty ? model.name : model.filter.path)"))
    }
  }

  private func createWorkbook() {
    let name = workbookName
    workbookName = ""
    Task { await model.createWorkbook(named: name) }
  }

  private var welcome: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        ToolButton("gearshape", model.preferences.help(.preferences)) { model.openSettings() }
          .toolbarGlass()
      }.padding(18)
      Spacer()
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 104, height: 104)
      Text("Folio").font(.system(size: 34, weight: .bold, design: .rounded)).padding(.top, 10)
      Text(L("A vault is a folder on your Mac that keeps your notes as Markdown files."))
        .font(.system(size: 15)).foregroundStyle(.secondary).padding(.top, 10)
      VStack(spacing: 12) {
        Button {
          model.chooseNewVault()
        } label: {
          Label(L("New Vault…"), systemImage: "plus").frame(width: 206, height: 26)
        }.buttonStyle(.borderedProminent)
        Button {
          model.chooseVault()
        } label: {
          Label(L("Open Vault…"), systemImage: "folder").frame(width: 206, height: 26)
        }.buttonStyle(.bordered)
        Text(L("Obsidian vaults in iCloud Drive work as they are."))
          .font(.system(size: 12)).foregroundStyle(.secondary)
        Button(L("Look at Example Notes")) { Task { await model.openExample() } }.buttonStyle(.link)
          .padding(.top, 10)
      }.controlSize(.large).padding(.top, 32).disabled(model.switching)
      Spacer()
      Spacer()
    }
    .background(
      LinearGradient(
        colors: [model.preferences.tint.opacity(0.075), .clear], startPoint: .topLeading,
        endPoint: .bottomTrailing))
  }

  private var splitView: some View {
    GeometryReader { geo in
      let prefs = model.preferences
      let listWidth = min(prefs.listWidth, max(230, geo.size.width - 510))
      let folders = prefs.showFolders && geo.size.width - listWidth - prefs.folderWidth >= 510
      let folderWidth = folders ? prefs.folderWidth : 0
      HStack(spacing: 0) {
        if !model.focusMode {
          if folders { FolderColumn(model: model).frame(width: prefs.folderWidth) }
          NotesColumn(model: model, showsFolders: folders).frame(width: listWidth)
        }
        DocumentColumn(model: model, showsFolders: folders && !model.focusMode)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .overlay(alignment: .topLeading) {
        if !model.focusMode {
          ZStack(alignment: .topLeading) {
            if folders {
              ColumnGrip(
                value: Binding(get: { prefs.folderWidth }, set: { prefs.folderWidth = $0 }),
                limits: 178...min(320, geo.size.width - listWidth - 510)
              ).offset(x: folderWidth - ColumnGrip.reach)
            }
            ColumnGrip(
              value: Binding(get: { listWidth }, set: { prefs.listWidth = $0 }),
              limits: 230...min(410, geo.size.width - folderWidth - 510)
            ).offset(x: folderWidth + listWidth - ColumnGrip.reach)
          }
        }
      }
    }
  }
}

private struct ColumnGrip: View {
  @Binding var value: Double
  let limits: ClosedRange<Double>
  @State private var start: Double?
  // The grip lies above both columns, so it can be caught from either side of the line.
  static let reach = 8.0
  var body: some View {
    Rectangle().fill(.quaternary).frame(width: 1).frame(width: Self.reach * 2)
      .contentShape(Rectangle())
      .pointerStyle(.columnResize)
      .gesture(
        DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { change in
          if start == nil { start = value }
          value = min(
            limits.upperBound, max(limits.lowerBound, (start ?? value) + change.translation.width))
        }.onEnded { _ in start = nil })
  }
}

private struct FolderColumn: View {
  @Bindable var model: Workspace
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ToolbarGlass {
        HStack(spacing: ToolbarMetrics.spacing) {
          Spacer()
          ToolButton("folder.badge.plus", L("New Folder")) { model.newFolder = true }.toolbarGlass()
          ToolButton("sidebar.left", model.preferences.help(.folders)) { model.perform(.folders) }
            .toolbarGlass()
        }.padding(.trailing, 8).frame(height: ToolbarMetrics.height)
      }.background(WindowHandle())
      VStack(alignment: .leading, spacing: 0) {
        item(.all, icon: "square.stack", count: model.snapshot.notes.count)
        item(.pinned, icon: "pin", count: model.rows.pinnedCount)
        Text(L("Folders")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
          .padding(.leading, 10).padding(.top, 12).padding(.bottom, 7)
      }.padding(.horizontal, 10)
      FolderTree(
        model: model,
        layout: FolderTreeLayout(
          rows: visibleFolderRows(model.snapshot.folders, expanded: model.state.expandedFolders)))
      Divider()
      HStack(spacing: 6) {
        VaultMenu(model: model)
        Spacer(minLength: 0)
        UpdateButton(model: model, showsText: true)
      }.padding(.horizontal, 17).frame(height: ToolbarMetrics.footer)
    }.background(Color(nsColor: .windowBackgroundColor))
  }

  private func item(_ scope: FolderScope, icon: String, count: Int) -> some View {
    let selected = model.filter == scope
    return Button {
      Task { await model.selectScope(scope) }
    } label: {
      HStack(spacing: 6) {
        Image(systemName: icon).font(.system(size: 15)).frame(width: 19).foregroundStyle(
          model.preferences.tint)
        Text(scope.title).font(.system(size: 13, weight: selected ? .semibold : .regular))
          .lineLimit(1)
        Spacer(minLength: 2)
        Text("\(count)").monospacedDigit().font(.system(size: 13, weight: .medium)).foregroundStyle(
          .secondary)
      }
      .padding(.leading, 5).padding(.trailing, 9).frame(height: FolderTreeLayout.rowHeight)
      .background(.primary.opacity(selected ? 0.085 : 0), in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
    }.buttonStyle(.plain).help(scope.path.isEmpty ? scope.title : scope.path)
  }
}

private struct FolderTree: View {
  @Bindable var model: Workspace
  let layout: FolderTreeLayout
  @State private var scrollOffset = 0.0
  @State private var position = ScrollPosition()
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

  var body: some View {
    GeometryReader { geometry in
      let range = layout.rowsNearViewport(
        offset: scrollOffset, viewportHeight: geometry.size.height)
      ScrollView {
        if voiceOver {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(layout.rows) { row in folderRow(row) }
          }.padding(.horizontal, 10)
        } else {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(layout.rows[range]) { row in folderRow(row) }
          }
          .padding(.horizontal, 10)
          .offset(y: Double(range.lowerBound) * FolderTreeLayout.rowHeight)
          .frame(maxWidth: .infinity, alignment: .leading)
          .frame(height: Double(layout.rows.count) * FolderTreeLayout.rowHeight, alignment: .top)
        }
        if !model.rows.tags.isEmpty { TagSection(model: model) }
      }
      .accessibilityIdentifier("folders-scroll")
      .scrollPosition($position)
      .onChange(of: model.filter) { _, scope in reveal(scope.path, height: geometry.size.height) }
      .onScrollGeometryChange(for: Double.self) { geometry in
        Double(geometry.contentOffset.y + geometry.contentInsets.top)
      } action: { _, offset in
        scrollOffset = offset
      }
      .overlay(alignment: .topLeading) {
        let sticky = layout.stickyRows(offset: scrollOffset, viewportHeight: geometry.size.height)
        ZStack(alignment: .topLeading) {
          ForEach(sticky.reversed()) { entry in
            folderRow(entry.row).padding(.horizontal, 10)
              .background(Color(nsColor: .windowBackgroundColor))
              .overlay(alignment: .bottom) { Divider().opacity(0.75) }
              .accessibilityIdentifier("pinned-folder-" + entry.row.path)
              .offset(y: entry.y)
          }
        }.frame(maxWidth: .infinity, alignment: .topLeading)
          .frame(
            height: max(
              0, (sticky.last?.y ?? -FolderTreeLayout.rowHeight) + FolderTreeLayout.rowHeight),
            alignment: .topLeading
          )
          .allowsHitTesting(!sticky.isEmpty)
      }
      .clipped()
    }
  }

  /// Scrolls only when the folder is out of view or behind the rows pinned above it.
  private func reveal(_ path: String, height: Double) {
    guard let index = layout.rows.firstIndex(where: { $0.path == path }) else { return }
    let row = FolderTreeLayout.rowHeight
    let y = Double(index) * row
    if y < scrollOffset + Double(layout.rows[index].depth) * row || y + row > scrollOffset + height
    {
      position.scrollTo(y: max(0, y - height / 2))
    }
  }

  private func folderRow(_ row: FolderTreeRow) -> some View {
    HStack(spacing: 0) {
      if row.depth > 0 {
        ForEach(0..<row.depth, id: \.self) { _ in
          Rectangle().fill(.primary.opacity(0.16)).frame(width: 1).frame(width: 14)
        }
      }
      if row.hasChildren {
        let expanded = model.state.expandedFolders.contains(row.path)
        Button {
          model.toggleFolderExpansion(row.path)
        } label: {
          Image(systemName: expanded ? "chevron.down" : "chevron.right")
            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            .frame(width: 24, height: FolderTreeLayout.rowHeight).contentShape(Rectangle())
        }.buttonStyle(.plain)
          .accessibilityLabel(expanded ? L("Collapse folder") : L("Expand folder"))
      } else if row.depth > 0 || layout.hasRootDisclosure {
        Spacer().frame(width: 24)
      }
      FolderButton(
        path: row.path, count: model.rows.folderCounts[row.path] ?? 0,
        selected: model.filter == .folder(row.path), tint: model.preferences.accent
      ) {
        Task { await model.selectScope(.folder(row.path)) }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }.frame(height: FolderTreeLayout.rowHeight)
  }
}

private struct TagSection: View {
  let model: Workspace
  @State private var showsAll = false
  private static let limit = 100

  var body: some View {
    let tags = model.rows.tags
    let selected: [String]? =
      if case .tags(let names) = model.filter { names.map { $0.lowercased() } } else { nil }
    VStack(alignment: .leading, spacing: 9) {
      Text(L("Tags")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
      TagFlow(spacing: 7) {
        chip(L("All Tags"), count: nil, selected: selected == []) {
          Task { await model.selectScope(.tags([])) }
        }
        ForEach(showsAll ? tags[...] : tags.prefix(Self.limit), id: \.name) { tag in
          chip(
            "#" + tag.name, count: tag.count,
            selected: selected?.contains(tag.name.lowercased()) == true
          ) {
            model.selectTag(
              tag.name, extending: NSEvent.modifierFlags.contains(.command))
          }
        }
        if !showsAll, tags.count > Self.limit {
          chip("+\(tags.count - Self.limit)", count: nil, selected: false) { showsAll = true }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.leading, 20).padding(.trailing, 12).padding(.top, 14).padding(.bottom, 12)
  }

  private func chip(
    _ title: String, count: Int?, selected: Bool, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
        .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 7).frame(height: 24)
        .background(
          selected ? AnyShapeStyle(model.preferences.tint) : AnyShapeStyle(.primary.opacity(0.09)),
          in: RoundedRectangle(cornerRadius: 6)
        ).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .help(count.map { L("\(title) · Notes: \($0)") } ?? title)
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

/// Places the tags in lines, each as wide as its text.
private struct TagFlow: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? .infinity
    let frames = frames(subviews, width: width)
    return CGSize(
      width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    for (view, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
      view.place(
        at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
        proposal: ProposedViewSize(frame.size))
    }
  }

  private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
    var x: CGFloat = 0
    var y: CGFloat = 0
    return subviews.map { view in
      var size = view.sizeThatFits(.unspecified)
      size.width = min(size.width, width)
      if x > 0, x + size.width > width {
        x = 0
        y += size.height + spacing
      }
      defer { x += size.width + spacing }
      return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
  }
}

private struct VaultMenu: View {
  let model: Workspace
  var body: some View {
    Menu {
      Button(L("New Vault…")) { model.chooseNewVault() }
      Button(L("Open Another Vault…")) { model.chooseVault() }
      Button(L("Show in Finder")) {
        if let vault = model.vault { NSWorkspace.shared.open(vault.root) }
      }
      Button(L("New Spreadsheet…")) { model.perform(.newWorkbook) }
      Button(L("New Folder…")) { model.newFolder = true }
      Button(L("Refresh")) { model.refresh() }
      Divider()
      Button(L("Close Vault")) { Task { await model.disconnect() } }
      Button(L("Close and Erase Local Index…")) { model.confirmForget = true }
    } label: {
      HStack(spacing: 6) {
        Image(systemName: "folder")
        Text(model.name).lineLimit(1).truncationMode(.middle)
        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9))
      }.foregroundStyle(.secondary).font(.system(size: 12))
    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize(
      horizontal: false, vertical: true)
  }
}

/// Beside the vault's name while a new version waits. Opens the update window again.
private struct UpdateButton: View {
  let model: Workspace
  let showsText: Bool
  var body: some View {
    if let version = model.updates.version {
      Button {
        model.updates.check()
      } label: {
        HStack(spacing: 4) {
          Image(systemName: "arrow.down.circle.fill")
          if showsText { Text(L("Update")).fontWeight(.medium) }
        }
        .font(.system(size: 12)).foregroundStyle(model.preferences.tint)
        .padding(.horizontal, showsText ? 8 : 4).frame(height: 22)
        .background(model.preferences.tint.opacity(0.13), in: Capsule())
        .fixedSize().hitTarget(6)
      }
      .buttonStyle(.plain).help(L("Folio \(version) is available"))
      .accessibilityLabel(L("Folio \(version) is available"))
    }
  }
}

private struct NotesColumn: View {
  let model: Workspace
  let showsFolders: Bool
  var body: some View {
    let visible = model.visibleSections
    VStack(spacing: 0) {
      ToolbarGlass {
        HStack(alignment: .center, spacing: ToolbarMetrics.spacing) {
          if showsFolders {
            VStack(alignment: .leading, spacing: 0) {
              Text(model.filter.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
              Text(L("Notes: \(model.rows.sections.reduce(0) { $0 + $1.notes.count })"))
                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }.overlay(WindowHandle()).help(model.filter.path)
          }
          Spacer(minLength: 0)
          libraryMenu.toolbarGlass()
          if !showsFolders {
            ToolButton("sidebar.left", model.preferences.help(.folders)) { model.perform(.folders) }
              .toolbarGlass()
            ToolButton("square.and.pencil", model.preferences.help(.newNote)) {
              model.perform(.newNote)
            }.toolbarGlass()
            ToolButton("tablecells", model.preferences.help(.newWorkbook)) {
              model.perform(.newWorkbook)
            }.toolbarGlass()
          }
        }.frame(height: ToolbarMetrics.height).padding(.leading, 22).padding(.trailing, 8)
      }.background(WindowHandle())
      if !showsFolders {
        NoteSearchButton(model: model).padding(.horizontal, 10).padding(.bottom, 5)
      }
      if !showsFolders && model.filter != .all {
        HStack {
          Text(model.filter.title).fontWeight(.medium).lineLimit(1)
          Spacer()
          Button(L("All Notes")) { Task { await model.selectScope(.all) } }.buttonStyle(.link)
        }.padding(.horizontal, 17).padding(.vertical, 7)
      }
      if visible.isEmpty {
        Spacer()
        if model.indexing {
          ProgressView().controlSize(.small)
        } else {
          Text(
            model.state.options(for: model.filter).layout == .attachments
              ? L("No Attachments") : L("No Notes")
          )
          .foregroundStyle(.secondary)
        }
        Spacer()
      } else if model.state.options(for: model.filter).layout == .list {
        NoteList(model: model, sections: visible)
      } else {
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
              ForEach(visible) { section in
                if !section.id.isEmpty {
                  NoteSectionHeader(title: section.id, first: section.id == visible.first?.id)
                }
                if model.state.options(for: model.filter).layout == .gallery {
                  LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 8)], spacing: 8) {
                    ForEach(section.notes) { note in
                      GalleryNote(model: model, note: note).id(note.path)
                    }
                  }
                } else {
                  LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 8)], spacing: 8) {
                    ForEach(section.notes) { note in
                      ForEach(Array(note.attachments.enumerated()), id: \.offset) { _, name in
                        AttachmentCard(model: model, note: note, name: name)
                      }
                    }
                  }
                }
              }
            }.padding(.horizontal, 10).padding(.bottom, 12)
          }.onChange(of: model.current, initial: true) { _, path in
            if let path { proxy.scrollTo(path) }
          }
        }
      }
      if model.snapshot.unavailable > 0 {
        Text(L("Not searchable: \(model.snapshot.unavailable) · Check downloads or permissions"))
          .font(.caption).foregroundStyle(.secondary).padding(6)
      }
      HStack(spacing: 6) {
        if !showsFolders {
          VaultMenu(model: model).frame(maxWidth: 125)
          UpdateButton(model: model, showsText: false)
        }
        Spacer(minLength: 2)
        if let progress = model.progress {
          Text(progress).font(.caption).foregroundStyle(.secondary)
        }
        Button {
          model.perform(.recent)
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "clock")
            if showsFolders { Text(L("Recent Notes")) }
            Text(model.preferences.shortcut(.recent).display)
          }.font(.system(size: 12)).foregroundStyle(.secondary).hitTarget(10)
        }.buttonStyle(.plain).help(model.preferences.help(.recent))
      }.frame(height: ToolbarMetrics.footer).padding(.horizontal, 17)
    }.background(Color(nsColor: .textBackgroundColor))
  }

  private var libraryMenu: some View {
    let options = model.state.options(for: model.filter)
    return Menu {
      Button(model.preferences.help(.newWorkbook)) { model.perform(.newWorkbook) }
      Divider()
      Button(options.layout == .gallery ? L("View as List") : L("View as Gallery")) {
        var next = options
        next.layout = options.layout == .gallery ? .list : .gallery
        model.setLibraryOptions(next)
      }
      if !model.rows.tags.isEmpty {
        Menu(L("Tags")) {
          Button(L("All Tags")) { Task { await model.selectScope(.tags([])) } }
          Divider()
          ForEach(model.rows.tags.prefix(200), id: \.name) { tag in
            Button("#\(tag.name)  \(tag.count)") { model.selectTag(tag.name) }
          }
        }
      }
      Divider()
      Menu(L("Sort By")) {
        Picker(
          L("Sort"),
          selection: Binding(
            get: { options.sort },
            set: { value in
              var next = options
              next.sort = value
              if value == .title {
                next.ascending = true
              } else if options.sort == .title || value == .automatic {
                next.ascending = false
              }
              model.setLibraryOptions(next)
            })
        ) {
          Text(L("Default (Date Edited)")).tag(LibrarySort.automatic)
          Text(L("Date Edited")).tag(LibrarySort.modified)
          Text(L("Date Created")).tag(LibrarySort.created)
          Text(L("Title")).tag(LibrarySort.title)
        }.pickerStyle(.inline)
        Divider()
        Picker(
          L("Order"),
          selection: Binding(
            get: { options.ascending },
            set: { value in
              var next = options
              next.ascending = value
              model.setLibraryOptions(next)
            })
        ) {
          Text(options.sort == .title ? L("Title, Z to A") : L("Newest First")).tag(false)
          Text(options.sort == .title ? L("Title, A to Z") : L("Oldest First")).tag(true)
        }.pickerStyle(.inline)
      }
      Menu(L("Group by Date")) {
        Picker(
          L("Group by Date"),
          selection: Binding(
            get: { options.grouping },
            set: { value in
              var next = options
              next.grouping = value
              model.setLibraryOptions(next)
            })
        ) {
          Text(L("Default")).tag(LibraryGrouping.automatic)
          Text(L("On")).tag(LibraryGrouping.on)
          Text(L("Off")).tag(LibraryGrouping.off)
        }.pickerStyle(.inline)
      }
      Button(options.layout == .attachments ? L("View Notes") : L("View Attachments")) {
        var next = options
        next.layout = options.layout == .attachments ? .list : .attachments
        model.setLibraryOptions(next)
      }
      Divider()
      Button(L("Reset to Defaults")) { model.setLibraryOptions(LibraryOptions()) }
    } label: {
      ToolbarGlyph(symbol: "ellipsis")
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    .frame(width: ToolbarMetrics.button, height: ToolbarMetrics.button)
    .help(L("View options")).accessibilityLabel(L("View options"))
  }
}

private struct GalleryNote: View {
  let model: Workspace
  let note: NoteSummary
  var body: some View {
    Button {
      model.selectFromList(note.path)
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        if let name = note.attachments.first(where: {
          Workspace.imageTypes.contains(
            (NoteResolver.split($0).path as NSString).pathExtension.lowercased())
        }), let vault = model.vault,
          let url = model.attachmentURL(
            name: NoteResolver.split(name).path, from: note.path, vault: vault),
          ["png", "jpg", "jpeg", "gif", "heic", "webp"].contains(url.pathExtension.lowercased())
        {
          AttachmentImage(url: url, maxPixels: 320).frame(height: 90).frame(maxWidth: .infinity)
            .thumbnailFrame()
        } else if note.path.isOtherDocumentPath {
          Image(systemName: note.path.isWorkbookPath ? "tablecells" : "globe").font(
            .system(size: 30, weight: .light)
          )
          .foregroundStyle(model.preferences.tint)
          .frame(maxWidth: .infinity).frame(height: 90)
          .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
        } else {
          VStack(alignment: .leading, spacing: 6) {
            Text(note.title).font(.system(size: 11, weight: .semibold)).lineLimit(2)
            Text(note.preview).font(.system(size: 10)).lineSpacing(2).foregroundStyle(.secondary)
              .lineLimit(3)
            Spacer(minLength: 0)
          }.frame(maxWidth: .infinity, alignment: .leading).padding(9).frame(height: 90)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
        }
        HStack(spacing: 5) {
          FormatBadge(path: note.path, tint: model.preferences.tint)
          if note.isClaudeArtifact { ClaudeBadge() }
          Text(note.title).font(.headline).lineLimit(1)
        }
        Text(
          model.state.options(for: model.filter).sort == .created ? note.created : note.modified,
          format: .dateTime.year().month().day().hour().minute()
        )
        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(
          model.current == note.path
            ? model.preferences.tint.opacity(0.18) : Color.primary.opacity(0.05),
          in: RoundedRectangle(cornerRadius: 9))
    }.buttonStyle(.plain).help(note.path)
  }
}

extension View {
  /// A border keeps a white picture apart from the list behind it.
  fileprivate func thumbnailFrame() -> some View {
    clipShape(RoundedRectangle(cornerRadius: 6)).overlay {
      RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.22), lineWidth: 1)
    }
  }
}

private struct AttachmentCard: View {
  let model: Workspace
  let note: NoteSummary
  let name: String
  var body: some View {
    let path = NoteResolver.split(name).path
    let url = model.vault.flatMap { model.attachmentURL(name: path, from: note.path, vault: $0) }
    Button {
      if let url, Workspace.imageTypes.contains(url.pathExtension.lowercased()) {
        model.showImage(url, in: note.path)
      } else {
        Task { await model.select(note.path) }
      }
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        if let url, Workspace.imageTypes.contains(url.pathExtension.lowercased()) {
          AttachmentImage(url: url, maxPixels: 320).frame(height: 90).frame(maxWidth: .infinity)
            .thumbnailFrame()
        } else {
          Image(systemName: "paperclip").font(.title).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity).frame(height: 90)
        }
        Text((path as NSString).lastPathComponent).font(.headline).lineLimit(1)
        Text(note.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
    }.buttonStyle(.plain).help(path)
  }
}

/// Beside the format of a page that Claude made.
struct ClaudeBadge: View {
  static let color = Color(red: 0.85, green: 0.42, blue: 0.24)

  var body: some View {
    Text(verbatim: "claude").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
      .padding(.horizontal, 5).frame(height: 15)
      .background(Self.color, in: RoundedRectangle(cornerRadius: 4)).fixedSize()
      .help(L("Artifact made with Claude"))
      .accessibilityElement(children: .ignore).accessibilityLabel(L("Artifact made with Claude"))
  }
}

struct FormatBadge: View {
  // One width for every format keeps the titles beside it in a straight line.
  static let width: CGFloat = 32
  let path: String
  let tint: Color
  var body: some View {
    let color = path.isWorkbookPath ? tint : path.isWebPagePath ? Color.orange : nil
    Text((path as NSString).pathExtension.uppercased())
      .font(.system(size: 9, weight: .bold)).lineLimit(1)
      .foregroundStyle(color.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
      .frame(width: Self.width, height: 15)
      .background(
        color?.opacity(0.15) ?? Color.primary.opacity(0.06),
        in: RoundedRectangle(cornerRadius: 4)
      )
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        path.isWorkbookPath
          ? L("Excel spreadsheet") : path.isWebPagePath ? L("Web page") : L("Markdown note"))
  }
}

func pathAbove(_ path: String?, in sections: [NoteSection]) -> String? {
  guard let path else { return nil }
  for section in sections {
    if let index = section.notes.firstIndex(where: { $0.path == path }) {
      return index > 0 ? section.notes[index - 1].path : nil
    }
  }
  return nil
}

struct NoteRow: View {
  let model: Workspace
  let note: NoteSummary
  let showsDivider: Bool
  @State private var hovered = false

  /// The full date, with the time for today while the column has room for it.
  private func dateLabel(_ date: Date) -> some View {
    let day = Date.FormatStyle.dateTime.year().month(.defaultDigits).day()
    return ViewThatFits(in: .horizontal) {
      if Calendar.current.isDateInToday(date) { Text(date, format: day.hour().minute()) }
      Text(date, format: day)
    }.lineLimit(1)
  }

  var body: some View {
    let selected = model.current == note.path
    let date =
      model.state.options(for: model.filter).sort == .created ? note.created : note.modified
    Button {
      model.selectFromList(note.path)
    } label: {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 6) {
            Text(note.title).font(.system(size: 14, weight: .semibold))
            if note.downloadRequired {
              Image(systemName: "icloud.and.arrow.down").foregroundStyle(.secondary)
            }
          }
          HStack(spacing: 8) {
            HStack(spacing: 4) {
              FormatBadge(path: note.path, tint: model.preferences.tint)
              if note.isClaudeArtifact { ClaudeBadge() }
            }
            dateLabel(date)
          }.font(.system(size: 12))
          Text(note.preview.isEmpty ? note.path : note.preview).font(.system(size: 12))
            .lineSpacing(3).foregroundStyle(.secondary)
            .lineLimit(model.preferences.previewLines, reservesSpace: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
        if let vault = model.vault,
          let name = note.attachments.first(where: {
            Workspace.imageTypes.contains(
              (NoteResolver.split($0).path as NSString).pathExtension.lowercased())
          }),
          let url = model.attachmentURL(
            name: NoteResolver.split(name).path, from: note.path, vault: vault)
        {
          AttachmentImage(url: url, maxPixels: 160, fills: true).frame(width: 46, height: 46)
            .thumbnailFrame()
        }
      }.lineLimit(1).padding(.horizontal, 12).frame(
        maxWidth: .infinity,
        minHeight: NoteListLayout.rowHeight(previewLines: model.preferences.previewLines),
        alignment: .leading
      )
      .background(
        selected
          ? model.preferences.tint.opacity(0.18) : Color.primary.opacity(hovered ? 0.045 : 0),
        in: RoundedRectangle(cornerRadius: 10)
      ).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .overlay(alignment: .bottom) {
        if !selected && showsDivider {
          Divider().padding(.horizontal, 12)
        }
      }
      .onHover { hovered = $0 }.help(note.path)
      .contextMenu {
        Button(
          model.pinTitle(note.path)
        ) {
          model.togglePin(note.path)
        }
        Button(L("Show in Finder")) {
          if let root = model.vault?.root {
            NSWorkspace.shared.activateFileViewerSelecting([root.appending(path: note.path)])
          }
        }
      }
  }
}
