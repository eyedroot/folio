# Folio design

Folio is a native macOS 15+ workspace for people who keep everyday notes in Markdown folders. The common path is to find a note, read it, make an edit and return to the list without losing the selection or scroll position. Support the keyboard, mouse and trackpad throughout that path.

Use Apple Notes on macOS 26 as the reference for column density, toolbar grouping and the prominence of the document. Its folder, list and note arrangement keeps the surrounding collection visible while writing. Follow the Apple Human Interface Guidelines for [layout](https://developer.apple.com/design/human-interface-guidelines/layout) and [typography](https://developer.apple.com/design/human-interface-guidelines/typography). Folio keeps its own Jade accent, file identities, Markdown modes and workbook controls.

## Window and navigation

| Region | Content and behavior |
| --- | --- |
| Folders | Show the active scope, disclosure controls and counts. Keep the vault switcher reachable when the folder column closes. |
| Notes | Keep the title prominent. When folder paths are enabled, use one secondary line above it for the path relative to the selected folder. Keep the nearest folder visible as the list narrows. Place the file type, date and configured preview lines below the title. Truncate long row titles and let the full title wrap in the document. Keep selection visible when focus moves to the editor. |
| Document | Give the page the remaining width. Keep creation and navigation at the edges of the toolbar and group tools for the current document together. Place clickable folder names beside the modification date and collapse ancestors into a menu when space runs out. Keep the file path and status in the footer. |
| Focus mode | Hide both navigation columns. Preserve the current file and the user's column choices on exit. |

Place the folders at the chosen window edge and the note list next to the document. The default edge is the left. Moving the sidebar preserves the reading direction, selection and editor focus. Keep the top-left window controls clear in either layout.

Start at the minimum content size of 840 × 540 pt. [LibraryView.splitView](Sources/FolioApp/LibraryView.swift) reserves room for the document before showing folders. Use the current column widths to determine whether all three fit. Test both sides of that transition by dragging the divider and resizing the window. Keep both sides of each divider draggable. Leave unused toolbar space available for window dragging and double-clicks.

## Native design tokens

The Swift definitions own the values. Use the same definitions in SwiftUI and AppKit when they draw the same content. Follow macOS appearance by default. Apply the user's Light or Dark choice to Folio windows and file panels without rebuilding the editor.

| Role | Source and use |
| --- | --- |
| Accent and highlights | [Preferences](Sources/FolioApp/Preferences.swift) supplies `tint` for SwiftUI and `accent` for AppKit. Use them for selection and active tools. Reserve `marker` for highlighted text. Keep user-selected folder colors independent. |
| Surfaces and depth | Use system backgrounds, primary labels, secondary metadata and system separators. Keep the page flat. Use [ToolbarGlass and toolbarGlass](Sources/FolioApp/ToolbarChrome.swift) for toolbar groups, including their material fallback on older systems. Reserve floating surfaces for temporary controls such as search. |
| Interface text | `interfaceFont(_:weight:)` in [InterfaceText](Sources/FolioApp/InterfaceText.swift) takes the size at the standard setting of 13 pt and applies the chosen family and size. Use it instead of `font(.system(size:))`. AppKit views draw with `Preferences.interfaceFont`. Scale fixed text heights by `lineScale`. |
| Document text | `Preferences.typography` holds the chosen [NoteTypography](Sources/FolioEditor/NoteTypography.swift), which owns `body`, `heading(_:)`, `titleTracking`, `code`, `lineHeight`, `lineSpacing` and `textColor`. System type for prose and monospaced type for code are the defaults. Keep heading levels distinguishable by size and weight. |
| Page width | [ContentWidth.points](Sources/FolioApp/Preferences.swift) includes both margins. Apply `NoteTypography.horizontalInset` once. Keep long code and wide tables within their own scrolling regions when they cannot wrap. |
| Toolbar and footer | [ToolbarMetrics](Sources/FolioApp/ToolbarChrome.swift) defines `height`, `button`, `spacing` and `footer`. Align adjacent bars and separators. Use `hitTarget(_:)` to enlarge small targets without shifting the glyph or covering another action. |
| Row density and shape | Use [FolderTreeLayout](Sources/FolioApp/LibraryOptions.swift) for the tree and [NoteListLayout.rowHeight(previewLines:showsFolderPaths:)](Sources/FolioApp/NoteList.swift) for note geometry. Follow [NoteRow](Sources/FolioApp/LibraryView.swift) for insets, thumbnail placement, rounded selection and the subtler hover fill. |
| Workbook | Use [SheetGridMetrics](Sources/FolioApp/SheetGridMetrics.swift) for cell geometry. Align headers with scrolled cells. Keep the active cell outline, address and formula field visible. Draw only the viewport. |

## Editing and feedback

- Keep reading and visual editing aligned down to the first baseline, paragraph breaks and attachment bounds. Share the block views. Markdown source keeps the same file and width preference. Preserve the insertion point during Korean composition.
- Keep focus visible independently of hover. Give icon buttons an accessibility label and help text. Use native disabled states for unavailable actions. Respect Reduce Motion and keep the final selection clear with animations off.
- Keep search over the current window. Arrow keys move through matches, Return opens the selection and Escape dismisses search. Return focus to the originating control on cancel.
- In [DocumentColumn](Sources/FolioApp/DocumentColumn.swift), keep the toolbar in place during loading. After loading, offer creation actions when no file is selected. Show a persistent warning with a recovery action when a save is blocked. Keep unsaved text available for comparison.
- Use [FolioStrings](Sources/FolioStrings) for English and the 28 translations. Use `L(…)` for complete phrases and `Language.locale` for dates and numbers. Check mixed Hangul and Latin titles, long paths and expanded labels. Let secondary commands collapse before the editor loses usable width.

## Visual checks

Run with synthetic files in a logged-in macOS session. Use the same language, font settings, appearance, content and display scale for each comparison.

```sh
export FOLIO_SNAPSHOTS="$(mktemp -d)"
swift test --filter 'InteractionTests/testModesSearchFocusAndSettingsRender|InteractionTests/testReadingAndVisualEditingDrawTheSamePage|VaultSwitchTests/testFolderButtonSwitchesVaultInWindowAndToastDoesNotTakeFocus|SheetPreviewTests/testSpreadsheetPageShowsTheGridInBothColumnLayouts'
open "$FOLIO_SNAPSHOTS"
```

| Captures | Inspect |
| --- | --- |
| `New-Reading`, `New-Visual`, `Same-*` | Compare the first paragraph below the title, list markers and the end of the page. Check both the initial view and the settled scroll position. |
| `New-Source`, `New-Focus`, `New-Search` | Check toolbar changes, page margins, match highlighting and keyboard focus. |
| `Vaults-Pinned`, `Vaults-Narrow` | Check the three-column window and the 840 × 540 pt minimum. Verify access to search, the current file and mode controls. |
| `Sheet-Light-*`, `Sheet-Dark-*` | Check the 840 and 1260 pt widths for clipped controls, header drift and selection contrast. |

Separately exercise empty, read-only and save-conflict states, increased contrast, larger text and keyboard-only navigation. [README images](Docs/Images) illustrate the product. Visual regression baselines remain pending user approval.
