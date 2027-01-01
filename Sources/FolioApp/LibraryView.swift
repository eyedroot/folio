import FolioCore
import FolioEditor
import FolioStrings
import SwiftUI

struct LibraryView: View {
  @Bindable var model: Workspace
  @State private var folderName = ""
  @State private var workbookName = ""

  static func hostingView(for model: Workspace) -> NSView {
    let host = NSHostingView(rootView: Localized(model.preferences) { LibraryView(model: model) })
    // The toolbar is inside the page. Counting the title bar again raises the minimum height.
    host.safeAreaRegions = []
    return host
  }

  var body: some View {
    ZStack {
      if model.session == nil { WelcomeView(model: model) } else { splitView }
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
    .overlay(alignment: .bottom) {
      SuccessToastView(toast: model.successToast, enabled: model.preferences.showSuccessMessages)
        .padding(.bottom, ToolbarMetrics.footer + 18)
    }
    .background(Color(nsColor: .textBackgroundColor))
    .tint(model.preferences.tint)
    .ignoresSafeArea()
    .shortcutTips()
    .sheet(item: $model.imageInsertion) { insertion in
      ImageInsertionSheet(model: model, insertion: insertion)
    }
    .sheet(item: $model.fileAction) { request in
      FileActionSheet(model: model, request: request)
    }
    .sheet(item: $model.historyRequest) { request in
      NoteHistoryView(
        model: model, session: request.session, path: request.path, documentID: request.id)
    }
    .sheet(isPresented: $model.showComparison) { ComparisonView(model: model) }
    .sheet(item: $model.readOnlyPreview) { preview in
      VStack(alignment: .leading, spacing: 12) {
        Label(preview.path, systemImage: "lock").interfaceFont(.headline)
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
        Text(
          choice.paths.first?.isOtherDocumentPath == true
            ? NoteResolver.split(choice.target).path : L("Choose the Linked Note")
        )
        .interfaceFont(.title2, weight: .bold).lineLimit(1).truncationMode(.middle)
        ScrollView {
          VStack(alignment: .leading) {
            ForEach(choice.paths, id: \.self) { path in
              Button(path) { model.chooseLinkedFile(path) }.buttonStyle(.link)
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

  private var splitView: some View {
    GeometryReader { geo in
      let prefs = model.preferences
      let right = prefs.sidebarOnRight
      let edge: Edge.Set = right ? .trailing : .leading
      let alignment: Alignment = right ? .topTrailing : .topLeading
      let minimumPage = 510.0
      let available = geo.size.width - minimumPage
      let listWidth = min(prefs.listWidth, max(230, available))
      let folders = prefs.showFolders && listWidth + prefs.folderWidth <= available
      let folderWidth = folders ? prefs.folderWidth : 0
      let sidebarWidth = model.focusMode ? 0 : folderWidth + listWidth
      let windowInset = right || model.focusMode ? ToolbarMetrics.windowControls : 0
      let toolbarWidth = geo.size.width - sidebarWidth - windowInset
      let showsLibraryTools = folders && !model.focusMode && toolbarWidth >= 512
      ZStack(alignment: alignment) {
        if !model.focusMode {
          if folders { FolderColumn(model: model).frame(width: folderWidth) }
          NotesColumn(model: model, showsFolders: folders, toolsInList: !showsLibraryTools)
            .id(model.activeVault?.id).frame(width: listWidth).padding(edge, folderWidth)
        }
        DocumentColumn(model: model, showsLibraryTools: showsLibraryTools, windowInset: windowInset)
          .id(model.activeVault?.id).padding(edge, sidebarWidth)
      }
      .overlay(alignment: alignment) {
        if !model.focusMode {
          ZStack(alignment: alignment) {
            if folders {
              ColumnGrip(
                value: Binding(get: { prefs.folderWidth }, set: { prefs.folderWidth = $0 }),
                limits: 178...min(320, available - listWidth), onRight: right, inset: folderWidth)
            }
            ColumnGrip(
              value: Binding(get: { listWidth }, set: { prefs.listWidth = $0 }),
              limits: 230...min(410, available - folderWidth), onRight: right, inset: sidebarWidth)
          }
        }
      }
    }
  }
}

struct ColumnGrip: View {
  @Binding var value: Double
  let limits: ClosedRange<Double>
  let onRight: Bool
  let inset: CGFloat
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
          let delta = onRight ? -change.translation.width : change.translation.width
          value = min(limits.upperBound, max(limits.lowerBound, (start ?? value) + delta))
        }.onEnded { _ in start = nil }
      )
      .offset(x: (inset - Self.reach) * (onRight ? -1 : 1))
  }
}

private struct SidebarButton: View {
  let model: Workspace
  var body: some View {
    ToolButton(
      model.preferences.sidebarOnRight ? "sidebar.right" : "sidebar.left",
      model.preferences.help(.folders)
    ) { model.perform(.folders) }.toolbarGlass()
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
          SidebarButton(model: model)
        }.padding(.trailing, 8).frame(height: ToolbarMetrics.height)
      }.background(WindowHandle())
      VStack(alignment: .leading, spacing: 0) {
        if let vault = model.activeVault {
          item(.all, icon: "square.stack", count: model.snapshot.notes.count)
            .folderDropTarget(model: model, item: vault, path: "")
            .frame(height: FolderTreeLayout.rowHeight)
        }
        item(.pinned, icon: "pin", count: model.rows.pinnedCount)
        Text(model.openVaults.count > 1 ? L("Vaults") : L("Folders")).interfaceFont(
          11, weight: .semibold
        ).foregroundStyle(.secondary)
          .padding(.leading, 10).padding(.top, 12).padding(.bottom, 7)
      }.padding(.horizontal, 10)
      FolderTree(model: model, layout: FolderTreeLayout(rows: model.folderTreeRows))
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
        Image(systemName: icon).interfaceFont(15).frame(width: 19).foregroundStyle(
          model.preferences.tint)
        Text(scope.title).interfaceFont(13, weight: selected ? .semibold : .regular)
          .lineLimit(1)
        Spacer(minLength: 2)
        Text("\(count)").monospacedDigit().interfaceFont(13, weight: .medium).foregroundStyle(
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
  @State private var tagsHeight: CGFloat = 0
  @State private var targetingRoot = false
  @State private var position = ScrollPosition()
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    GeometryReader { geometry in
      let range = layout.rowsNearViewport(
        offset: scrollOffset, viewportHeight: geometry.size.height)
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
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
          if !model.rows.tags.isEmpty {
            TagSection(model: model).id(model.activeVault?.id)
              .onGeometryChange(for: CGFloat.self) {
                $0.size.height
              } action: {
                tagsHeight = $0
              }
          }
          if model.openVaults.count == 1, let vault = model.activeVault {
            let treeHeight = Double(layout.rows.count) * FolderTreeLayout.rowHeight
            let available =
              geometry.size.height - treeHeight - (model.rows.tags.isEmpty ? 0 : tagsHeight)
            if available >= FolderTreeLayout.rowHeight {
              Label(L("Move to Top Level"), systemImage: FolderSymbol.vault)
                .interfaceFont(12, weight: .medium)
                .lineLimit(1).foregroundStyle(model.preferences.tint)
                .padding(.horizontal, 8).frame(height: FolderTreeLayout.rowHeight)
                .frame(maxWidth: .infinity)
                .background(
                  model.preferences.tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 8)
                )
                .opacity(targetingRoot ? 1 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .folderDropTarget(
                  model: model, item: vault, path: "", rootHighlight: $targetingRoot
                )
                .frame(height: available).padding(.horizontal, 10)
                .accessibilityHidden(true)
            }
          }
        }
      }
      .accessibilityIdentifier("folders-scroll")
      .scrollPosition($position)
      .onChange(of: model.filter, initial: true) { _, scope in
        reveal(scope.path, height: geometry.size.height)
      }
      .onChange(of: model.pendingFolder?.destination) { _, path in
        if let path {
          reveal(path, height: geometry.size.height, vaultID: model.pendingFolder?.vaultID)
        }
      }
      .onChange(of: model.scopeReselection) { _, _ in
        reveal(model.filter.path, height: geometry.size.height)
      }
      .onChange(of: model.activeVault?.id) { _, _ in
        reveal(model.filter.path, height: geometry.size.height)
      }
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
  private func reveal(_ path: String, height: Double, vaultID: String? = nil) {
    guard
      let index = layout.rows.firstIndex(where: {
        $0.vaultID == (vaultID ?? model.activeVault?.id) && $0.path == path
      })
    else { return }
    let row = FolderTreeLayout.rowHeight
    let y = Double(index) * row
    if y < scrollOffset + Double(layout.rows[index].depth) * row || y + row > scrollOffset + height
    {
      position.scrollTo(y: max(0, y - height / 2))
    }
  }

  @ViewBuilder private func folderRow(_ row: FolderTreeRow) -> some View {
    if let item = model.openVaults.first(where: { $0.id == row.vaultID }) {
      let root = row.path.isEmpty
      let active = item === model.activeVault
      let pending = model.pendingFolder?.vaultID == item.id ? model.pendingFolder : nil
      let expanded =
        row.hasChildren
        && (root
          ? item.isExpanded || pending != nil
          : (pending?.expanded ?? item.settings.expandedFolders).contains(row.path))
      HStack(spacing: 0) {
        Color.clear.frame(width: Double(row.depth) * FolderTreeLayout.indent)
        if row.hasChildren {
          let title =
            root
            ? (expanded ? L("Collapse vault") : L("Expand vault"))
            : (expanded ? L("Collapse folder") : L("Expand folder"))
          Button {
            if root {
              item.isExpanded.toggle()
            } else {
              model.toggleFolderExpansion(row.path, in: item)
            }
          } label: {
            Image(systemName: expanded ? "chevron.down" : "chevron.right")
              .interfaceFont(10, weight: .semibold).foregroundStyle(.secondary)
              .frame(width: FolderTreeLayout.disclosureWidth, height: FolderTreeLayout.rowHeight)
              .contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityLabel(title).help(title)
        } else if row.depth > 0 || layout.hasRootDisclosure {
          Spacer().frame(width: FolderTreeLayout.disclosureWidth)
        }
        if root {
          vaultButton(item, active: active)
            .folderDropTarget(model: model, item: item, path: "")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          FolderItem(model: model, item: item, path: row.path)
        }
      }.frame(height: FolderTreeLayout.rowHeight)
        .allowsHitTesting(pending == nil)
        .background(alignment: .leading) {
          if row.depth > 0 || expanded {
            folderGuides(row, expanded: expanded)
          }
        }
    }
  }

  private func folderGuides(_ row: FolderTreeRow, expanded: Bool) -> some View {
    let height = FolderTreeLayout.rowHeight
    let middle = height / 2
    let indent = FolderTreeLayout.indent
    let center = FolderTreeLayout.disclosureWidth / 2
    let x = center + Double(row.depth) * indent
    return Path { path in
      for level in row.continuingGuides {
        let column = center + Double(level) * indent
        path.move(to: CGPoint(x: column, y: 0))
        path.addLine(to: CGPoint(x: column, y: height))
      }
      if row.depth > 0 {
        let parent = x - indent
        if row.continuingGuides.last == row.depth - 1 {
          path.move(to: CGPoint(x: parent, y: middle))
        } else {
          path.move(to: CGPoint(x: parent, y: 0))
          path.addLine(to: CGPoint(x: parent, y: middle - 4))
          path.addQuadCurve(
            to: CGPoint(x: parent + 4, y: middle), control: CGPoint(x: parent, y: middle))
        }
        path.addLine(to: CGPoint(x: row.hasChildren ? x - 6 : x + center - 2, y: middle))
      }
      if expanded {
        path.move(to: CGPoint(x: x, y: middle + 7))
        path.addLine(to: CGPoint(x: x, y: height))
      }
    }
    .stroke(.primary.opacity(contrast == .increased ? 0.38 : 0.2), lineWidth: 1)
    .allowsHitTesting(false).accessibilityHidden(true)
  }

  private func vaultButton(_ item: OpenVault, active: Bool) -> some View {
    Button {
      Task {
        if active { await model.selectScope(.all) } else { await model.selectVault(item) }
      }
    } label: {
      HStack(spacing: 6) {
        Image(systemName: FolderSymbol.vault)
          .interfaceFont(15, weight: .medium)
          .frame(width: 18, height: 18).accessibilityHidden(true)
        Text(item.name).lineLimit(1).truncationMode(.middle)
        Spacer(minLength: 0)
        if active { Image(systemName: "checkmark").interfaceFont(11, weight: .bold) }
      }
      .interfaceFont(13, weight: .semibold)
      .foregroundStyle(active ? model.preferences.tint : Color.primary)
      .padding(.leading, 6).padding(.trailing, 10)
      .frame(maxHeight: .infinity).contentShape(Rectangle())
    }
    .buttonStyle(.plain).help(item.vault.root.path)
    .accessibilityAddTraits(active ? .isSelected : [])
    .contextMenu {
      VaultContextActions(model: model, item: item)
    }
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
      let expanded = model.state.tagsExpanded
      let title = expanded ? L("Collapse tags") : L("Expand tags")
      Button {
        model.toggleTags()
        showsAll = false
      } label: {
        HStack(spacing: 6) {
          Text(L("Tags"))
          Text(tags.count, format: .number.locale(Language.locale)).monospacedDigit()
          Spacer()
          Image(systemName: expanded ? "chevron.down" : "chevron.right")
        }.interfaceFont(11, weight: .semibold).foregroundStyle(.secondary)
          .frame(height: 26).padding(.trailing, 7).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityLabel(title).help(title)
      if expanded {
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
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.leading, 20).padding(.trailing, 12).padding(.top, 14).padding(.bottom, 12)
  }

  private func chip(
    _ title: String, count: Int?, selected: Bool, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Text(title).interfaceFont(12, weight: .medium).lineLimit(1)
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
      if model.openVaults.count > 1 {
        ForEach(model.openVaults) { item in
          Button {
            Task { await model.selectVault(item) }
          } label: {
            if item === model.activeVault {
              Label(item.name, systemImage: "checkmark")
            } else {
              Text(item.name)
            }
          }.help(item.vault.root.path)
        }
        Divider()
      }
      Button(L("New Vault…")) { model.chooseNewVault() }
      Button(L("Open Another Vault…")) { model.chooseVault() }
      if let item = model.activeVault {
        Button(L("Rename Vault…")) {
          model.fileAction = FileAction(kind: .rename, item: item, path: "")
        }
        VaultSettingsSyncActions(model: model, item: item)
        if let undo = item.latestUndo {
          Button(undo.title) { Task { await model.undoMove(in: item, id: undo.id) } }
        }
      }
      Button(L("Show in Finder")) {
        if let vault = model.vault { NSWorkspace.shared.open(vault.root) }
      }
      Button(L("New Spreadsheet…")) { model.perform(.newWorkbook) }
      Button(L("New Folder…")) { model.newFolder = true }
      Button(L("Refresh")) {
        model.activeVault?.retrySettingsSync()
        model.refresh()
      }
      Divider()
      Button(L("Close Vault")) { Task { await model.disconnect() } }
      Button(L("Close and Erase Local Index…")) { model.confirmForget = true }
    } label: {
      HStack(spacing: 6) {
        Image(systemName: FolderSymbol.vault).accessibilityHidden(true)
        Text(model.name).lineLimit(1).truncationMode(.middle)
        Image(systemName: "chevron.up.chevron.down").interfaceFont(9)
      }.foregroundStyle(.primary).interfaceFont(13, weight: .semibold)
        .contentShape(Rectangle())
    }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize(
      horizontal: false, vertical: true
    )
    .contextMenu {
      if let item = model.activeVault { VaultContextActions(model: model, item: item) }
    }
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
        .interfaceFont(12).foregroundStyle(model.preferences.tint)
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
  let toolsInList: Bool
  var body: some View {
    let visible = model.visibleSections
    VStack(spacing: 0) {
      ToolbarGlass {
        HStack(alignment: .center, spacing: ToolbarMetrics.spacing) {
          if showsFolders {
            VStack(alignment: .leading, spacing: 0) {
              Text(model.filter.title).interfaceFont(13, weight: .bold).lineLimit(1)
              Text(
                model.listSelectionCount > 1
                  ? L(
                    "Selected: \(model.listSelectionCount.formatted(.number.locale(Language.locale)))"
                  )
                  : L("Notes: \(model.rows.sections.reduce(0) { $0 + $1.notes.count })")
              )
              .interfaceFont(11).foregroundStyle(.secondary).lineLimit(1)
            }.overlay(WindowHandle()).help(model.filter.path)
          }
          Spacer(minLength: 0)
          libraryMenu.toolbarGlass()
          if !showsFolders { SidebarButton(model: model) }
          if toolsInList {
            NewFileMenu(model: model)
          }
        }.frame(height: ToolbarMetrics.height).padding(.leading, 22).padding(.trailing, 8)
      }.background(WindowHandle())
      if toolsInList {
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
          }.onChange(of: NoteListPosition(model: model), initial: true) { _, position in
            if let path = position.cursor { proxy.scrollTo(path) }
          }
        }
      }
      Divider()
      HStack(spacing: 6) {
        if !showsFolders {
          VaultMenu(model: model).frame(maxWidth: 125, alignment: .leading)
          UpdateButton(model: model, showsText: false)
        }
        if model.snapshot.unavailable > 0, model.progress == nil,
          showsFolders || model.listSelectionCount <= 1
        {
          unavailableNotes
        }
        Spacer(minLength: 2)
        if !showsFolders, model.listSelectionCount > 1 {
          Text(
            L("Selected: \(model.listSelectionCount.formatted(.number.locale(Language.locale)))")
          )
          .interfaceFont(.caption).foregroundStyle(.secondary).lineLimit(1).layoutPriority(1)
        } else if let progress = model.progress {
          Text(progress).interfaceFont(.caption).foregroundStyle(.secondary)
        }
        Button {
          model.perform(.recent)
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "clock")
            if showsFolders { Text(L("Recent Notes")) }
            if showsFolders || model.listSelectionCount <= 1 {
              Text(model.preferences.shortcut(.recent).display)
            }
          }.interfaceFont(12).foregroundStyle(.secondary).fixedSize().hitTarget(10)
        }.buttonStyle(.plain).shortcutTip(model.preferences.help(.recent))
          .accessibilityLabel(model.preferences.help(.recent))
      }.frame(height: ToolbarMetrics.footer).padding(.horizontal, 17)
    }.background(Color(nsColor: .textBackgroundColor))
  }

  private var unavailableNotes: some View {
    let count = model.snapshot.unavailable
    let text = L("Not searchable: \(count) · Check downloads or permissions")
    return ViewThatFits(in: .horizontal) {
      Text(text).fixedSize()
      HStack(spacing: 4) {
        Image(systemName: "exclamationmark.icloud")
        Text(count, format: .number.locale(Language.locale)).monospacedDigit()
      }.fixedSize()
    }
    .interfaceFont(.caption).foregroundStyle(.secondary).help(text)
    .accessibilityElement(children: .ignore).accessibilityLabel(text)
    .accessibilityIdentifier("unavailable-notes")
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
    .shortcutTip(L("View options")).accessibilityLabel(L("View options"))
  }
}

private struct GalleryNote: View {
  let model: Workspace
  let note: NoteSummary
  var body: some View {
    NoteListItem(model: model, note: note) { title in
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
          Image(systemName: note.path.documentSymbol).font(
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
          title.interfaceFont(.headline).lineLimit(1)
        }
        Text(
          model.state.options(for: model.filter).sort == .created ? note.created : note.modified,
          format: .dateTime.year().month().day().hour().minute()
        )
        .interfaceFont(.caption).foregroundStyle(.secondary).lineLimit(1)
      }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(
          model.isSelectedInList(note.path)
            ? model.preferences.tint.opacity(0.18) : Color.primary.opacity(0.05),
          in: RoundedRectangle(cornerRadius: 9))
    }.help(note.path)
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
      } else if path.vaultFileKind != nil {
        model.follow(name, from: note.path)
      } else {
        Task { await model.select(note.path) }
      }
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        if let url, Workspace.imageTypes.contains(url.pathExtension.lowercased()) {
          AttachmentImage(url: url, maxPixels: 320).frame(height: 90).frame(maxWidth: .infinity)
            .thumbnailFrame()
        } else {
          Image(systemName: path.documentSymbol).interfaceFont(.title).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity).frame(height: 90)
        }
        Text((path as NSString).lastPathComponent).interfaceFont(.headline).lineLimit(1)
        Text(note.title).interfaceFont(.caption).foregroundStyle(.secondary).lineLimit(1)
      }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
    }.buttonStyle(.plain).help(path)
  }
}

/// Beside the format of a page that Claude made.
struct ClaudeBadge: View {
  @Environment(\.interfaceFont) private var interface
  static let color = Color(red: 0.85, green: 0.42, blue: 0.24)

  var body: some View {
    Text(verbatim: "claude").interfaceFont(9, weight: .bold).foregroundStyle(.white)
      .padding(.horizontal, 5).frame(height: 15 * interface.lineScale)
      .background(Self.color, in: RoundedRectangle(cornerRadius: 4)).fixedSize()
      .help(L("Artifact made with Claude"))
      .accessibilityElement(children: .ignore).accessibilityLabel(L("Artifact made with Claude"))
  }
}

extension String {
  var documentSymbol: String {
    switch vaultFileKind {
    case .pdf: "doc.richtext"
    case .workbook, .csv, .xls: "tablecells"
    case .webPage: "globe"
    case .markdown: "doc.text"
    case .json: "curlybraces"
    case nil: "paperclip"
    }
  }
}

struct FormatBadge: View {
  // One width for every format keeps the titles beside it in a straight line.
  static let width: CGFloat = 32
  let path: String
  let tint: Color
  @Environment(\.interfaceFont) private var interface
  var body: some View {
    let color: Color? =
      switch path.vaultFileKind {
      case .workbook, .csv, .xls: tint
      case .webPage: .orange
      case .pdf: .red
      case .json: .indigo
      default: nil
      }
    Text((path.vaultFileKind?.primaryExtension ?? (path as NSString).pathExtension).uppercased())
      .interfaceFont(9, weight: .bold).lineLimit(1)
      .foregroundStyle(color.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
      .frame(width: Self.width * interface.lineScale, height: 15 * interface.lineScale)
      .background(
        color?.opacity(0.15) ?? Color.primary.opacity(0.06),
        in: RoundedRectangle(cornerRadius: 4)
      )
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(formatName)
  }

  private var formatName: String {
    switch path.vaultFileKind {
    case .pdf: L("PDF document")
    case .workbook, .xls: L("Excel spreadsheet")
    case .webPage: L("Web page")
    case .json: L("JSON document")
    case .csv: L("CSV table")
    case .markdown: L("Markdown note")
    default: (path as NSString).pathExtension.uppercased()
    }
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
  let showsFolderPaths: Bool
  let rowHeight: Double
  @State private var hovered = false
  @Environment(\.interfaceFont) private var interface

  /// The full date, with the time for today while the column has room for it.
  private func dateLabel(_ date: Date) -> some View {
    let day = Date.FormatStyle.dateTime.year().month(.defaultDigits).day().locale(Language.locale)
    return ViewThatFits(in: .horizontal) {
      if Calendar.current.isDateInToday(date) { Text(date, format: day.hour().minute()) }
      Text(date, format: day)
    }.lineLimit(1)
  }

  private var attachmentCount: some View {
    let count = note.attachments.count.formatted(.number.locale(Language.locale))
    return HStack(spacing: 2) {
      Image(systemName: "paperclip")
      Text(count)
    }.accessibilityElement(children: .ignore)
      .accessibilityLabel(L("Attachments: \(count)"))
      .help(L("Attachments: \(count)"))
  }

  private var details: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) {
        if !note.attachments.isEmpty { attachmentCount }
        if let bytes = note.fileSize, !note.downloadRequired {
          Text(
            Int64(bytes),
            format: .byteCount(style: .file, spellsOutZero: false).locale(Language.locale))
        }
      }.fixedSize()
      if !note.attachments.isEmpty { attachmentCount.fixedSize() }
      Color.clear.frame(width: 0, height: 0)
    }
    .interfaceFont(11).monospacedDigit().foregroundStyle(.secondary)
  }

  private func folderText(_ path: String) -> Text {
    let folderColor = Color.primary.opacity(0.68)
    guard let separator = path.range(of: " › ", options: .backwards) else {
      return Text(verbatim: path).foregroundColor(folderColor)
    }
    return Text(verbatim: String(path[..<separator.upperBound])).foregroundColor(.secondary)
      + Text(verbatim: String(path[separator.upperBound...])).foregroundColor(folderColor)
  }

  var body: some View {
    let selected = model.isSelectedInList(note.path)
    let date =
      model.state.options(for: model.filter).sort == .created ? note.created : note.modified
    NoteListItem(model: model, note: note) { title in
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 5) {
          if showsFolderPaths {
            let folder = NoteFolderPath.label(
              folder: note.folder, scope: model.filter, vaultName: model.name)
            let appearance = model.state.appearances[note.folder] ?? FolderAppearance()
            let tint = Color(nsColor: appearance.tint(model.preferences))
            HStack(spacing: 4) {
              Image(systemName: note.folder.isEmpty ? FolderSymbol.vault : appearance.symbol)
                .foregroundStyle(tint).accessibilityHidden(true)
              let candidates = NoteFolderPath.candidates(folder)
              ViewThatFits(in: .horizontal) {
                ForEach(Array(candidates.dropLast().enumerated()), id: \.offset) { _, candidate in
                  folderText(candidate).fixedSize(
                    horizontal: true, vertical: false)
                }
                folderText(candidates.last ?? folder)
                  .lineLimit(1).truncationMode(.middle)
              }
            }
            .interfaceFont(11)
            .padding(.horizontal, 4).padding(.vertical, 1)
            .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
            .frame(height: 15 * interface.lineScale + 4, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: folder))
            .accessibilityIdentifier("note-folder-" + note.path)
          }
          HStack(spacing: 6) {
            title.interfaceFont(14, weight: .semibold)
            if note.downloadRequired {
              Image(systemName: "icloud.and.arrow.down").foregroundStyle(.secondary)
            }
          }
          HStack(spacing: 8) {
            HStack(spacing: 4) {
              FormatBadge(path: note.path, tint: model.preferences.tint)
              if note.isClaudeArtifact { ClaudeBadge() }
            }
            dateLabel(date).layoutPriority(1)
            Spacer(minLength: 0)
            details
          }.interfaceFont(12)
          Text(
            note.path.isWebPagePath && !model.relatedNotes(for: note.path).isEmpty
              ? L("Linked notes") + " · "
                + model.relatedNotes(for: note.path).map(\.title).joined(separator: ", ")
              : note.preview.isEmpty
                ? (showsFolderPaths ? (note.path as NSString).lastPathComponent : note.path)
                : note.preview
          ).interfaceFont(12)
            .lineSpacing(3).foregroundStyle(.secondary)
            .lineLimit(model.preferences.previewLines, reservesSpace: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
        if let vault = model.vault,
          let name = note.attachments.first(where: {
            Workspace.imageTypes.contains(
              (NoteResolver.split($0).path as NSString).pathExtension.lowercased())
          })
        {
          NoteThumbnail(
            vault: vault, attachments: model.snapshot.attachments,
            name: NoteResolver.split(name).path, source: note.path, modified: note.modified
          )
        }
      }.lineLimit(1).padding(.horizontal, 12).frame(
        maxWidth: .infinity,
        minHeight: rowHeight,
        alignment: .leading
      )
      .background {
        RoundedRectangle(cornerRadius: 10)
          .fill(
            selected
              ? model.preferences.tint.opacity(0.18) : Color.primary.opacity(hovered ? 0.045 : 0)
          )
          .padding(.vertical, selected && model.listSelectionCount > 1 ? 1 : 0)
      }.contentShape(Rectangle())
    }
    .overlay(alignment: .bottom) {
      if !selected && showsDivider {
        Divider().padding(.horizontal, 12)
      }
    }
    .onHover { hovered = $0 }.help(note.path)
    .onChange(of: note.path) { _, _ in hovered = false }

  }
}
