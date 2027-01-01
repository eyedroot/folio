# Folio Guide

English | [한국어](Guide.ko.md)

[Back to the README](../README.md)

## Build and run

You need macOS 15 or later, Swift 6.2 or later and Xcode. The first build downloads Swift Markdown, cmark, ZIPFoundation and Sparkle.

```sh
make test
make run
```

- `make build` creates `dist/release/Folio.app`, signed for local use.
- `make smoke` builds the Release app and checks the CLI and MCP server in a temporary folder. It needs Python 3.
- `make debug` creates `dist/debug/Folio.app`.
- `open Package.swift` opens the project in Xcode. Use the bundle to test the app icon and the built-in CLI.
- `make benchmark` measures indexing and search with 10,000 synthetic notes in a temporary folder and deletes them afterwards.

## Updates

A build you make yourself does not check for updates. The version from [GitHub Releases](https://github.com/eyedroot/folio/releases) works like this:

- Folio looks for a new version every 30 minutes and shows its changes in a window. You can install it, skip it or decide later. After you put a version off, its window stays away for a day, but a newer version appears at the next check. A checkbox in the window downloads and installs later versions by itself.
- While a new version waits, an Update button stays beside the vault's name. Click it to open the window again.
- Choose Folio > Check for Updates… to check at once. Settings > View and Appearance turns the automatic check and the automatic download on or off.
- The check reads a file from GitHub. It sends no notes and no information about your Mac beyond the request itself.

[Releasing Folio](Releasing.md) describes how to publish a version.

## Opening a vault

A vault is a folder that keeps your notes. If you have none yet, choose New Vault on the start screen, in the File menu or in the vault menu. Pick a name and a location, and Folio makes the folder and opens an empty note. The note becomes a file once you write in it. Folio never replaces an existing folder.

Choose Open Vault or drag a folder onto the start screen. If you drop a single supported file, Folio asks you to choose a folder that contains it and opens that folder as a vault.

- To keep work and personal notes open together, press ⇧⌘O and open a second folder. With two or more vaults, a stack of layers marks each vault in the sidebar. Its folders appear below it. Click a vault or a folder to switch. In a two-column window use the vault menu below the note list.
- Choose Settings > View and Appearance > Sidebar Position to move the folders and note list to either side of the document. The default is Left. The note list stays next to the document, even when the window is too narrow to show folders.
- The list, search, tags and pins apply to the active vault. Control-click a vault to change its display name in Folio. Its Finder name and path stay the same.
- When you return to Folio, it checks the active vault’s note list and the folders in all open vaults. When your Mac wakes, Folio checks immediately and again after 3 and 10 seconds. If iCloud takes longer, choose Refresh from the vault menu once the files appear in Finder.
- Folio reopens the vaults that were open when you quit. Closing the last vault returns you to the start screen. If a folder is unavailable or Folio loses access, choose it again.

Open Example creates a separate vault under Application Support. The samples are saved on disk and are not overwritten when reopened. Before connecting real notes, make a backup and try a copy first.

| Action | Default shortcut |
| --- | --- |
| New vault / open vault / open file | ⌥⌘N / ⇧⌘O / ⌘O |
| New note / new spreadsheet / save | ⌘N / ⇧⌘N / ⌘S |
| New tab / close tab or window | ⌘T / ⌘W |
| Go back / forward | ⌘[ / ⌘] |
| Outdent / indent | ⌥⌘[ / ⌥⌘] |
| Select a tab in the active pane | ⌘1–9 with two or more tabs |
| Pin or unpin the note | ⇧⌘P |
| Select all in the list / move to Trash / undo | ⌘A / ⌘⌫ / ⌘Z |
| Find note / find folder / recent notes | ⌘P / ⌘L / ⇧⌘E |
| Find in note / search vault | ⌘F / ⇧⌘F |
| Revision history | ⇧⌘H |
| Sidebar / focus mode | ⌘B / ⇧⌘R |
| Reading or visual editing / Markdown source | ⌘E / ⇧⌘M |
| Bold / italic / strikethrough | ⌘B / ⌘I / ⇧⌘X |
| Link / highlight / checklist | ⌘K / ⌃⌘H / ⇧⌘L |
| Heading 1–6 | ⌘1–6 with one tab, ⌥⌘1–6 with two or more tabs |
| Body text | ⌘0 |
| Settings | ⌘, |

Hover over a toolbar button to see its name and assigned shortcut. Change shortcuts under Keyboard Shortcuts in Settings. ⌘B makes text bold while text is selected in an editor or cells are selected in a spreadsheet, and toggles the sidebar otherwise. ⌃⌘S also toggles the sidebar. ⌘H hides Folio and ⌥⌘H hides other apps. Both shortcuts are reserved for macOS. The file name of a new note follows its first heading. Pinned and recent notes are kept per device.

A message appears at the bottom of the window after pinning or unpinning, saving manually or as a copy, restoring a revision, creating a folder, vault or spreadsheet, adding attachments, copying code or paths, renaming or moving an item. Turn off Show success messages in Settings → View and Appearance to hide these messages. Conflicts and errors remain visible.

## Tabs, split view and note windows

- Press ⌘T, then choose a note from the list or press ⌘P to find one. The plus button adds another tab. Click a tab to switch back. Click its × or press ⌘W to close it.
- With two or more tabs, press ⌘1 through ⌘9 to select a tab by its position from the left. In split view, only the active pane switches tabs. If the number is out of range, the current note and its formatting stay unchanged. You can also choose View → Tabs.
- Drag a tab by its title. Drop it in the middle of the document or outside the window to open a separate window. Drop it at the left or right edge to split the view, or in the opposite pane to move it there. Press Esc to cancel. The same commands are available when you right-click the tab.
- Drag a note from the list or a tab to the right edge of the document. Both show the same preview of the new pane. Drop when the border lights up. If the view is already split, the note opens in the existing right pane. Click either pane to direct the toolbar, shortcuts and note list to it. Each pane has its own tabs. Move the pointer over the center divider. When the divider lights up and the pointer becomes a horizontal arrow, drag to resize the panes. Closing the last tab on one side leaves the other side open.
- Command-click a Markdown note in the list to open it in a separate editing window without the folders or note list. If the note is already visible, its editor moves to the new window. Select it again to bring that window forward.
- Right-click a note for the same opening options. Switching tabs saves the current edits first. If a save fails, resolve the conflict before leaving the note. Switching vaults saves open notes and closes their tabs and separate windows.

## Reading and editing

Existing notes open in reading mode, or in the mode chosen in Settings. Reading and visual editing draw a note the same way. In a long note the title appears in the top bar once the first heading scrolls away. The book, pencil and `</>` buttons at the top switch between reading, visual editing and Markdown source, and the current mode is highlighted. A double-click on an empty part of the toolbar or on its title zooms or minimizes the window, as set for title bars in macOS.

New notes open in visual editing with the cursor in the title. Press Return at the end of the title to start an empty paragraph. Press Backspace there to remove it and return to the end of the title. You can also click the title to edit it while working in a table.

If a note has no level 1 heading (`# Title`), its file name appears below the date. Clicking this title or editing the body leaves it out of the file. Editing the title adds a level 1 heading and keeps the file name unchanged.

The file name of a new note follows its title. Folio renames the file when you stop typing or open another note. An existing note is renamed too if its file was named after its title. When the name is taken, Folio adds a number, as in `Meeting 2.md`. The file keeps its name if you gave it one that differs from the title or if another note links to it.

Use Settings > View and Appearance > Document > Table of Contents to choose Right (default), Left or Off. Click a heading to jump to it in reading, visual editing or Markdown source. Drag the divider between the note and the table of contents to change its width. Drag it all the way to the outer edge to fold the list. Drag the short handle back toward the note or click it to restore the previous width. Folio remembers the width and folded state on this Mac. When space is limited, open the list from the button at the selected edge. Notes with no headings or just a single level 1 heading keep the full width.

In reading and visual editing, point to a heading to see an arrow on its left. Click it to fold the text up to the next heading of the same or a higher level, and click again to unfold it. Folio remembers folded headings per note on this Mac and never changes the Markdown file. Following a link into a folded part or moving the cursor there unfolds it. The first level 1 heading of a note does not fold.

- Visual editing covers headings, paragraphs, lists, checkboxes, quotes and table cells. Tab and Shift+Tab move between table cells. The paragraph menu adds tables, code blocks, callouts and Mermaid diagrams.
- Markdown takes effect while you type: `## `, `- `, `1. `, `- [ ] `, `> `, `---`, ```` ``` ```` and inline marks such as `**bold**`, `` `code` `` and `==highlight==`. Tab and Shift+Tab indent list items. Math, footnotes, `%%comments%%` and a note list after `[[` are not supported in visual editing.
- Press ⌘V to paste images or files in visual editing or Markdown source. Visual editing displays images in the note and inserts links for files such as PDFs and ZIP archives. Press ⌘Z once to undo a batch of pasted links. The copied files stay in the vault.
- Folio copies external files into the attachment folder set in Obsidian, or beside the note if no folder is set. It adds a number to duplicate names and links to files already in the vault using relative paths. Folders, hidden files, symbolic links and Markdown notes cannot be attached.
- Drag the edge of an image to resize it, or choose a size in its menu. The width is saved as in Obsidian, for example `![[photo.png|1200]]`. An image can be wider than the text.
- Paste a single HTTPS image address such as `https://example.org/photo.jpg`. Visual editing shows the image and source domain. Markdown source inserts `![](<https://example.org/photo.jpg>)`. Pasting saves only the address. Addresses in prose or code and ordinary page links stay as text.
- To keep a linked image, click Save to Vault above the image in visual editing. For narrow images, click the download icon or choose Save to Vault from the globe menu. Once the download finishes, Folio replaces that image’s URL with a relative path. Press ⌘Z to restore the original URL. The downloaded file stays in the vault.
- Folio also displays a direct image address typed in its own paragraph and converts it to Markdown image syntax when you resize it. For an image address without a file extension, use `![Product photo](https://example.org/photo)`.
- Folio requests images up to 12 MiB from their hosts as you view a note. Turn off Load external images in notes under Settings → View and Appearance to prevent automatic requests.
- When you resize an image or table, guides appear at 50%, 75% and 100% of the text width and at wider sizes where space permits. Nearby tables and images in the same note also provide guides. The active line becomes solid when an edge snaps to it. The current width appears at the top right. Hold Option while dragging to resize freely.
- Settings offer three text widths, one to three preview lines in the note list, line numbers in code blocks and wrapping of long code lines. Line numbers are never selected or copied. With wrapping off, horizontal scrolling stops at the end of the longest line.
- Under Settings → View and Appearance → Appearance, choose System, Light or Dark. System follows macOS by default. Your choice applies only to Folio and persists when you reopen the app.
- Settings → View and Appearance has separate fonts and sizes for the interface (11–17 pt), documents (12–28 pt) and code blocks (10–24 pt). Changes apply to open windows at once. Bullets, numbers and checkboxes align with the first line when you change the document font or size. Reset Fonts under Preview restores the standard fonts. Code inside a sentence uses the code font at the size of the sentence. Menus, alerts and spreadsheet cells keep their own fonts.
- Letters that a font lacks, such as Hangul in Georgia, come from a font that macOS chooses. If a chosen font is removed from the Mac, Folio uses the system font.
- Choose Note Link Color under Settings → View and Appearance to change the preview and links in the note. Turn on Match Accent Color to use the app accent again.
- Images and tables can be placed left, center or right. Pressing the selected button again restores the default. Folio saves the placement as a comment before the block, such as `<!-- folio-align: center -->`. Other apps may align the block differently.
- Table column alignment is saved in the Markdown separator row as `:---`, `:---:` or `---:`.
- [Obsidian callouts](https://help.obsidian.md/callouts) such as `> [!summary]`, `> [!warning]+` and `> [!tip]-` are supported. Typing `> [!notice]` in an empty paragraph and pressing Return moves into the callout body. Folding a callout in reading mode does not change the file.
- Code blocks are highlighted by language. Without a language, common keywords, strings, comments and numbers are highlighted. `text`, `plain` and unsupported languages use one color.
- The mode menu at the bottom switches to Markdown source. Use it for nested syntax and plugin-specific blocks.

### Tables in notes

In visual editing, inserting a table in an empty paragraph replaces that paragraph and puts the cursor in the first cell. Click the `+` at the top right of a cell to add a column to the right. Click the `+` at the bottom left to add a row below it.

When a note ends with a table, click the blank space below it or press Tab in its last cell to start a paragraph. Repeated clicks leave the file unchanged until you type. Press Backspace in the empty paragraph to return to the last cell. Clicking below a table in reading mode keeps the note in reading mode.

Drag within the text of one cell to select text. Drag from text or padding into another cell to select a rectangle. Choose Merge Cells above the selection. Click a merged cell to see Unmerge Cells in the same place. You can also click the first cell and Shift-click the last one to select a range. Click a page margin to clear the selection and close the floating menu.

Control-click a cell or its padding to open the table menu. Control-click inside the selection to act on the whole range. Control-clicking outside it targets the new cell.

Click Edit table (…) at the top right of the table to open the four groups of controls. With a range or a merged cell selected, the panel opens to Selected Cells. Table Borders… and Cell Borders… stay at the bottom of the panel in every group.

| Group | Controls |
| --- | --- |
| Entire Table | Headers, alternating rows and table position |
| Selected Cells | Cell color and alignment, merging and unmerging |
| Rows and Columns | Insert rows above or below, insert columns on either side, align a column, delete rows or columns |
| Size and Alignment | Table width, row height, equal column widths, table position, column and cell alignment |

- Use the first row as a horizontal header, the first column as a vertical header, both or neither.
- Hover to the left of a row or above a column to see its handle. Click to select the row or column, or drag and release at the insertion line to move it. Pause at the edge to scroll. Press Escape to cancel or ⌘Z to undo a move.
- Rows or columns linked by a merged cell move together. Colors, text alignment, cell borders and column widths move with them. Headers stay in the first row or column.
- Control-click a cell or a range and choose Cell alignment, then Left, Center or Right. The same buttons appear above a range or merged cell. Click the selected button again or choose Default to follow each column's alignment.
- Drag a divider to change the widths of the two neighboring columns. Drag the lower corner to resize the table and adjust the minimum row height. Rows grow to fit their contents.
- Color the selection or turn on alternating row backgrounds. Reset Table Style keeps merged regions intact.
- Control-click a cell and choose Table Borders… to style the entire grid, just the outside border or just the inside lines. Pick a color from the palette or use Custom Color on the right. Choose a width from 0.5 to 6 pt or choose No Border to hide the lines.
- Control-click a selected cell or range and choose Cell Borders… to style all four sides of each selected cell. Individual colors and widths take precedence over the table defaults. When neighboring cells share an edge, the most recently applied cell style takes precedence. Choose Selected Cells and Reset Borders to use the defaults again.
- Preview the changes in the table, then choose Apply. Press Esc to cancel the preview or ⌘Z to undo the last set of changes together.
- Control-click a single cell and choose Merge Right or Merge Down to include the next cell. Values appear in their original order and return to their original cells when you unmerge them.
- The cell menu adds rows above or below the selection and columns to its left or right. Merged cells that cross the insertion point grow to include the new row or column. The formatting panel also sets the table position and alignment of the selected column.
- Delete Row and Delete Column remove entire rows or columns, including their contents. For a range, the menu shows how many will be removed. The same actions are available in the formatting panel. A table must retain at least one row and one column. If you delete the first row, the next row becomes the first row and keeps the column alignment. Press ⌘Z to restore the deleted cells and their formatting.

Cell text and column alignment stay in the Markdown table. Folio stores individual cell alignment, dimensions, headers, colors, borders and merged regions in a `<!-- folio-table: … -->` comment above it. Other editors can read the individual cells even if they ignore this formatting. Excel workbooks use separate controls.

### Slash commands

In visual editing and Markdown source, type `/` at the start of a line or after a space. Keep typing to filter, for example `/table`, and choose with ↑↓ and Return or with the mouse. Esc closes the menu and leaves the typed text. The menu stays closed in code blocks and URLs. It is not available in table cells, quotes and callouts of the visual editor.

Type `/image` or `/photo` and choose Insert Image. Click Choose File… to select an image on your Mac. For an external image, enter an HTTPS address in Image URL, choose how to store it and press Return. Addresses without a file extension also work.

- **Insert Link Only** saves the address in the note and loads the image from its original site. This is the initial selection.
- **Save to Vault** downloads the original file to the Obsidian attachment folder and inserts a relative path. If you haven’t set an attachment folder, Folio saves the file beside the note. You can explicitly save an image even when automatic loading is off. The saved image remains available offline or if the original link breaks.

Folio remembers the choice from the last successful URL insertion. If the download fails, you can retry or switch to Insert Link Only without retyping the address. Canceling leaves the command in place.

After `/link` or `/embed`, type a title or path to choose a note. Folio writes `[[folder/note.md]]` or `![[folder/note.md]]`. An embed shows up to 256 KiB and 100 blocks of the target note. Notes that contain themselves and embeds inside embeds appear as a message or a link instead.

## List and search

- Click an item in the note list and move with ↑↓. After you click into the text or a cell, the arrow keys work there.
- Opening a note with ⌘P expands its parent folders in the sidebar and selects the folder that contains it. Notes at the vault root open in All Notes. Selecting a note directly in the list keeps the current list.
- Click a folder beside the modification date above the note to see that folder’s contents while keeping the note open. For long paths, use the ellipsis menu to reach hidden parent folders.
- In ⌘P, type `.` to see each supported file type and its count in the current vault. You can select an extension even when its count is zero. Use `.pdf` to list PDFs, or `.pdf contract` to narrow the results by title or path.
- Search vault (⇧⌘F) shows up to three matching lines per note and highlights the query. It lists up to 60 notes.
- Click an image to browse the images of that note with ←→. Double-click or pinch to zoom, and click the background or press Esc to close.
- Leave focus mode with the button at the top left, ⇧⌘R or Esc, including while editing. Esc first cancels any input composition or dismisses an open search or command menu.

## File opening

Markdown notes (`.md`) open in Folio. In Settings → File Opening, choose Folio or your Mac’s default app for each of the other 6 file types. HTML combines `.html` and `.htm` for file opening and search. Either extension finds both. All start in Folio. The setting applies to all vaults on this Mac and leaves Finder’s file associations unchanged. To use the other app just once, Control-click the file in the list.

- Select a file in the list or search results, or follow a link in a note. Restoring a window or moving through the list with the arrow keys never launches another app.
- You can edit Markdown (`.md`) and Excel (`.xlsx`). Other formats are read-only. When you follow a link to a PDF, JSON, CSV or XLS file, use the back button at the bottom to return to the note.
- The list hides HTML, PDF, JSON, CSV and XLS files in Obsidian’s attachment folder and in resource folders created by browsers. You can still open those files from links or with Open File (⌘O).

### PDF and JSON

- Click a numbered thumbnail on the left of a PDF to jump to that page. With a thumbnail selected, press ↑ or ↓ to turn pages. The selection follows the page as you scroll. The sidebar button at the bottom left hides or shows the thumbnails. In narrow panes the list starts closed and the File menu contains zoom and search controls.
- In a PDF, use the arrows at the bottom to turn pages, or enter a page number and press Return. Press ⌘+ or ⌘= to zoom in and ⌘- to zoom out. Click the percentage to fit the page to the available width. Find text with ⌘F and use ⌘G or ⇧⌘G to step through the results. Scanned pages may have no searchable text.
- A link such as `[[Guide.pdf#page=2]]` opens page 2. You can also add a clickable card with `![[Guide.pdf|Trip guide]]`. If a PDF requires a password, enter it when prompted.
- The JSON reader uses separate colors for keys, strings, numbers, booleans and `null`. Line numbers appear on the left and the current view’s line count appears at the bottom. Even lines have a subtle background tint. Wrapping a long line keeps its number and tint. Use ⌘F to find text.
- Single-line JSON opens in the indented view. Switching between Source and Formatted leaves the file untouched. In a narrow window, the document and braces icons switch views. Invalid JSON opens as source. Folio also shows the source when formatting would exceed 4,194,304 UTF-16 input units, 128 nesting levels, 200,000 tokens or 16 MiB of output.

### CSV and XLS

CSV files open in a grid. Formulas appear as text. Folio displays the original text if quotes are malformed or the table exceeds 256 columns or 200,000 cells. CSV and JSON files can be up to 16 MiB. Save them as UTF-8 or as UTF-16 with a byte order mark. Older Excel workbooks (`.xls`) open in the built-in macOS Quick Look viewer.

## Spreadsheets

Use the pencil menu in the toolbar to choose New Note (`.md`) or New Spreadsheet (`.xlsx`). Control-click a folder to create a file there. ⌘N opens a note and ⇧⌘N prompts for a spreadsheet name.

### Cells and formulas

- Select a cell and type to replace its contents. Double-click or press F2 to edit the existing value. Enter `C5` or `A1:B4` in the address box to jump there.
- Type `=(` in D1, click A1 and continue with `+`, B1 and `)`. D1 remains active. You can also use the formula bar. Type `=SUM(` and drag from A1 to C1 to insert `A1:C1`. Click or drag over column letters or row numbers to insert a range such as `A:B` or `1:3`.
- Use the arrow keys to pick a reference and Shift with the arrows to extend it. Press ⌘T or F4 to cycle through `A1`, `$A$1`, `A$1` and `$A1`. Return commits and moves down, Tab moves right, and Shift reverses either direction. Esc cancels the edit.
- Copy and paste cells in Folio or drag the small square at the bottom right of the selection to fill adjacent cells. Relative references adjust to the destination. Cut and paste keeps references unchanged. Select two or more numbers with a constant step to continue the series with the fill handle.
- In an empty cell below or to the right of numbers, choose Insert → AutoSum, check the range and press Return. If you select the numbers first, Folio adds totals in empty result cells.
- Formulas support arithmetic, powers, percentages, comparisons, text concatenation and the following functions.

| Purpose | Functions |
| --- | --- |
| Totals and statistics | `SUM`, `AVERAGE`, `MIN`, `MAX`, `COUNT`, `COUNTA`, `COUNTBLANK`, `PRODUCT` |
| Conditions and logic | `IF`, `IFERROR`, `AND`, `OR`, `NOT`, `SUMIF`, `COUNTIF`, `AVERAGEIF` |
| Numbers | `ABS`, `INT`, `ROUND`, `ROUNDUP`, `ROUNDDOWN` |

### Rows, columns and cell formatting

- Click a row number or column letter to select it. Drag across headers or Shift-click to extend the selection. Control-click to insert, delete or clear contents. Deleting rows or columns shifts the remaining cells. Clearing contents keeps their positions and formatting.
- Drag a header boundary to change row height or column width. Double-click the right edge of a column header to fit its contents.
- Select a range, then Control-click and choose Cell Format. The shortcut is ⌘1 with one tab in the active pane or ⌥⌘1 with two or more tabs. Set the font, size, underline, strikethrough, alignment, wrapping, number format, text color and fill. Under Borders, choose the outer edges, inner lines or individual sides and set the line style and color. After you click Apply, ⌘Z undoes the changes together. Number formats include grouped integers, date, time, date and time, and scientific notation. These change how a number appears and leave its value intact.

### Sheets, images and charts

- Use + at the bottom to add a worksheet. Double-click its tab or Control-click and choose Rename. Drag tabs to reorder them, or move them left or right from the context menu. The menu also offers Duplicate and Delete. A workbook must have at least one sheet. Each tab remembers its selection and scroll position while the workbook is open.
- Choose an image, text box or shape from Insert. You can also drop an image file onto the sheet or paste an image. Images and shapes float above the cells and keep their position when rows or columns are inserted. Drag to move, drag a corner to resize or double-click to edit the properties.
- Select a table, then choose a column, bar, line or pie chart from Insert → Chart. Double-click a chart to change the title, type, data range and use of the first row and column. Charts update with their source values. A chart supports up to 8 data series and 10,000 rows. Pie charts show positive values from the first data series.

### Saving and compatibility

- Folio saves changes 750 ms after you commit an edit. Workbooks can be up to 32 MiB. If another app changes the file, you can save a copy or reopen the original.
- For workbooks saved in other apps, Folio preserves existing formatting in the file and limits editing to cell values. Dates may appear as serial numbers. Folio blocks unsafe edits to structures such as shared and array formulas. Folio cannot calculate cross-sheet references or named ranges. It blocks structural changes when it cannot adjust references safely.

## HTML pages

Choose an `.html` or `.htm` file in the list to open it as a full page. Pages are view-only and Folio does not change the file. The page reloads when the file changes.

- Link from a note with `[[report.html]]` or add a card with `![[report.html]]`. Clicking the card opens the full page. The slash commands for links and embeds also offer HTML files.
- Turn on **Preview** in the menu beside the card to display HTML inside a note. Choose the width and height in the same menu. The choice applies to every embed of that file in this vault on this Mac. Previews block scripts and external connections.
- The HTML row’s preview lists the notes that reference the file. Choose a note from **Linked notes** at the bottom of the full page. Use ⌘[ and ⌘] to move back and forward through documents in the current tab.
- UTF-8 files that do not declare an encoding are read as UTF-8.
- Scripts and network access are blocked by default. Allow them per file under Restricted at the bottom, and only for files you trust. Unencrypted `http` addresses may stay blocked even when network access is allowed.
- Agents with write access can save artifacts and other pages with the MCP tool `save_artifact`. The note list shows an orange `claude` badge beside pages that Claude made. Folio recognizes them by the page's `claude:` metadata or by the source that it records when an agent saves a page, so older artifacts that you copy in yourself may have no badge. Many artifacts need scripts, which you allow per file.
- External links open in the default browser. On a page with scripts allowed, Folio shows the address first.
- Finding text within a page and searching the content of HTML files are not supported. Search by name or path.

## Mermaid diagrams

Choose Mermaid Diagram in the paragraph menu of the visual editor. You can also type ```` ```mermaid ```` in an empty paragraph and press Return, or paste a whole code block like this one.

The diagram appears below the code when you stop typing. In reading mode, Source shows the code and a click enlarges the diagram. On a syntax error Folio shows the source and, when known, the line and column.

```mermaid
flowchart LR
    A[Edit note] --> B{Changed elsewhere}
    B -->|No| C[Save to file]
    B -->|Yes| D[Keep a copy]
```

The [Mermaid 13.0.0](https://github.com/mermaid-js/mermaid/releases/tag/mermaid%4013.0.0) files and license are in `Sources/FolioApp/Mermaid`. Folio runs WebKit in a separate process only while it draws a new diagram, and the process exits after 2 seconds without a request. Notes and the enlarged view show a PDF. The diagram cache holds up to 24 diagrams and 3 MiB per vault and is cleared when the vault changes. External images and link actions are blocked. A block can have up to 50,000 UTF-16 code units and 1,000 edges. If drawing takes longer than 8 seconds, Folio shows the source.

## Folders and the note list

Click the arrow to the left of a folder to show or hide its subfolders. A line connects the arrow to each immediate subfolder and ends at the last one. Parent folders stay pinned at the top while you scroll.

The menu above the note list offers list, gallery and attachment views, sorting by edit date, creation date or title, sort order and date groups. View settings are saved per vault and folder. By default the most recently edited notes come first.

- Control-click a folder to create a note, spreadsheet or subfolder there or to rename it. The sidebar shows a new or moved folder while the file operation runs. If the operation fails, the original tree returns. Choose Change Icon and Color to search for an icon and pick a color. Reset restores the folder symbol and app accent.
- In the list or gallery, Option-Command-click to add or remove individual files, Shift-click or use Shift with ↑ or ↓ to select a range, and press ⌘A to select the entire current list. Esc clears a multiple selection.
- Drag the selection to a folder in the same vault or Control-click a selected item and choose Move to… or Move to Trash. Control-clicking an unselected item acts on that item alone. With the list focused, ⌘⌫ moves the selected files to the Mac’s Trash.
- Drag a folder to the top or bottom edge of another folder and release at the insertion line to place it at that level. Dropping between top-level folders moves a nested folder to the vault root. Changing parents moves the folder in Finder. Reordering siblings changes only their sidebar order.
- Drop a folder on the center of another folder’s row in the same vault to move it inside. To return a nested folder to the top level, Control-click it and choose Move to Top Level, or drop it on the vault name or All Notes. With one vault open, you can also drop it in the empty area at the bottom of the sidebar when Move to Top Level appears. You can also Control-click a file or folder and choose Move to, then search for a destination.
- Click Undo in the message after a move or deletion to return each file to its original folder. If messages are off or the message has disappeared, press ⌘Z in the list or use the vault menu. While the vault stays open, you can undo up to 20 actions in reverse order, including file and folder moves, renames and file deletions. Folio leaves any new file at the original path untouched.
- Links to a renamed or moved item may break. Folio leaves links in other notes untouched.
- Control-click an item in the list or gallery and choose Rename File to edit the name while keeping the extension. For Markdown, Change Title edits the first level 1 heading or adds one if missing. Press Return to apply or Esc to cancel.
- The badge above each title uses the sidebar icon and color. Notes saved directly in the selected folder show its name. Notes in subfolders show a relative path. Notes at the vault root show the vault name. Long paths shorten from the beginning to keep the nearest folder visible. Hover over a row to see the full path. Show folder paths is on by default under Settings → View and Appearance → Note List.
- The line below the title shows the file format and modification date, or the creation date when sorted by date created. The attachment count and file size appear on the right when space permits.

Press ⌘L to find a folder by name or path. Without a query the panel shows the whole tree, and results name the parent folders so that folders with the same name can be told apart.

### Vault settings sync

**Sync Vault Settings** in the vault menu starts on for each vault on this Mac. It shares folder icons, colors and order, pinned notes, list views, sorting, grouping and the vault display name. The app accent and the font families and sizes for the interface, document text and code blocks also sync. Expanded folders, recent and open notes, folded headings and HTML permissions stay on this Mac.

The first time you open a vault, Folio imports the accent and fonts from this Mac. The active vault controls the appearance of the app. Close all vaults to return to the original Mac preferences. Font names and sizes sync independently. Folio keeps the name of a missing font and uses a system font until you install it. It does not copy font files. The System accent follows each Mac’s own accent.

Each Mac writes its own `.folio/settings-<UUID>.json` inside the vault. Anyone with access to the vault can read these settings, including relative paths. Your file sync service must transfer the hidden folder. Turning sync off leaves existing files in place. When you turn it back on, Folio loads the shared settings and keeps a local backup of your previous choices.

Folio backs up existing custom settings before migration. Defaults alone create no file. Changes to different folders and pins merge independently. For the same setting or sibling order, the later edit wins. Choose **Restore Previous Vault Settings…** to reapply the last local backup across the vault. If a file is unreadable, Folio keeps the local settings. After downloading or repairing the file, choose **Settings Sync Failed. Retry**.

## Tags

Click Tags below the folders to expand or collapse the list of `#tags` from the text and the `tags` property of each note. The list starts collapsed. Folio remembers the last choice per vault. Choose a tag to see its notes, or All Tags for every note with a tag. ⌘-click more tags to narrow the list to notes that have all of them. A tag includes the tags nested below it, so `#work` also finds `#work/plan`. Case does not matter. Clicking a tag in a note does the same. Start with `#` in `⌘P` to find a tag and show its notes. In a two-column window the tags are in the menu above the note list. Text in code and numbers such as `#123` are not tags.

## Revision history

Press ⇧⌘H or Revision History below a document to see earlier versions. The list shows the time of each save with the number of added and removed lines, such as `+5 −1`. Use ↑↓ to move between revisions.

- **Markdown** compares the source line by line and marks the characters that changed within a line. **Viewer** draws tables and checklists as in reading mode and colors added and removed blocks. Unchanged parts are folded and open with a click.
- By default you see what changed up to the next revision. Current Version shows everything that changed since then.
- For spreadsheets, Folio compares the values and formulas of changed cells and shows the earlier content as a table.
- Restoring a revision keeps the current content in the history first.
- While you keep typing, Folio makes a new revision every 5 minutes. Settings accept every save or 1 to 60 minutes. Restoring, agents, changes from other apps and large deletions always make one.
- Folio keeps the last 20 revisions of each document. Settings accept 1 to 999. The history is stored only on this Mac.

## Saving and recovery

- Notes are saved 500 ms after you stop typing or when you switch notes. Folio compares the original version again before saving.
- Autosave stops on a conflict. Check the content under Compare and Recover and save a copy. If the original folder is not writable, save to another folder. A note saved on the Mac may not have reached your other devices through iCloud yet.
- In `~/Library/Application Support/Folio/`, `Index` can contain note text for search, `Recovery` unsaved drafts and `History` earlier versions. These files are not encrypted separately. Close and Erase Local Index in the vault menu removes the index, recent notes and local settings. Shared pins and other synced settings return when you reopen the vault.
- Do not connect one folder to two sync services at the same time. Files that are not downloaded may be missing from search.
- Folio does not run Obsidian plugins and leaves `.obsidian` and hidden files outside its own settings alone. Plugin-specific syntax and editing of Canvas and Bases files are not supported.
- Markdown notes that are not valid UTF-8 open read-only. Notes over 200,000 UTF-16 code units are edited without syntax highlighting.

## Connecting agents

Select the entire vault or one top-level folder. Access includes its subfolders. Existing registrations keep their scope until you confirm the change.

[CLI and MCP guide](Agents.md) (Korean) covers permissions, the 25 tools, commands, installation and removal. Settings connect Claude Code, Codex, Cursor, Antigravity, Grok and OpenCode. A registration uses the path of the executable inside the bundle. After moving the app, choose Apply Changes… under Agent Connections in Settings.

## Contributing

[AGENTS.md](../AGENTS.md) describes the product goal, the rules for file safety and memory, and how to test. `CLAUDE.md` imports it, and [AGENTS.ko.md](../AGENTS.ko.md) is the Korean translation.

## App icon

The bundle uses `Resources/Folio-Mint.icns`. The vector source is `Resources/Folio-Mint.svg`.

## Verification record

[Release tests and performance](Verification.md) (Korean) explains how to create 10,000 notes and measure the memory of Folio, WebKit and the macOS helper processes together.

## Code structure

| Module | Responsibility |
| --- | --- |
| FolioStrings | Interface text in 29 languages |
| FolioCore | File coordination and edit locks, SQLite index, Markdown parsing, links, revision history and comparison |
| FolioSheets | Cell and format model, formula calculation, XLSX reading and writing |
| FolioEditor | NSTextView and TextKit 2, input composition, selection, Markdown editing commands |
| FolioApp | SwiftUI windows, shortcuts, saving and recovery, reading mode, Mermaid worker process |
| FolioPanels · FolioPicker | Selecting vaults, Markdown notes and attachments |
| FolioAgent | Tool calls, MCP server, agent registration |
| FolioCLI | CLI arguments, standard input and output |
