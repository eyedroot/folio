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

- Folio looks for a new version once a day and shows its changes in a window. You can install it, skip it or decide later. A checkbox in the window downloads and installs later versions by itself.
- While a new version waits, an Update button stays beside the vault's name. Click it to open the window again.
- Choose Folio > Check for Updates… to check at once. Settings > View and Appearance turns the daily check and the automatic download on or off.
- The check reads a file from GitHub. It sends no notes and no information about your Mac beyond the request itself.

[Releasing Folio](Releasing.md) describes how to publish a version.

## Opening a vault

A vault is a folder that keeps your notes. If you have none yet, choose New Vault on the start screen, in the File menu or in the vault menu. Pick a name and a location, and Folio makes the folder and opens an empty note. The note becomes a file once you write in it. Folio never replaces an existing folder.

If you already have Markdown notes, choose their folder once with Open Vault and Folio remembers it. The next launch reopens the last vault with the same folder and note. Each vault remembers the note you read last.

Close Vault in the vault menu brings back the start screen on the next launch. If Folio loses access to the folder or cannot find it, choose the folder again.

Look at Example Notes creates a separate vault under Application Support. The samples are saved on disk and are not overwritten when reopened. Before connecting real notes, make a backup and try a copy first.

| Action | Default shortcut |
| --- | --- |
| New vault / open vault / open file | ⌥⌘N / ⇧⌘O / ⌘O |
| New note / new spreadsheet / save | ⌘N / ⇧⌘N / ⌘S |
| Pin or unpin the note | ⇧⌘P |
| Find note / find folder / recent notes | ⌘P / ⌘L / ⇧⌘E |
| Find in note / search vault | ⌘F / ⇧⌘F |
| Revision history | ⌘H |
| Sidebar / focus mode | ⌘B / ⇧⌘R |
| Reading or visual editing / Markdown source | ⌘E / ⇧⌘M |
| Bold / italic / strikethrough | ⌘B / ⌘I / ⇧⌘X |
| Link / highlight / checklist | ⌘K / ⇧⌘H / ⇧⌘L |
| Heading 1–6 / body | ⌘1–6 / ⌘0 |
| Settings | ⌘, |

Change shortcuts under Keyboard Shortcuts in Settings. ⌘B makes text bold while text is selected in an editor or cells are selected in a spreadsheet, and toggles the sidebar otherwise. ⌃⌘S also toggles the sidebar. Folio uses ⌘H, which normally hides an app, for the revision history. If you give the history another shortcut, ⌘H hides the app again. The first heading of a new note becomes its file name, and later heading changes do not move the file. Pinned and recent notes are kept per device.

## Reading and editing

Existing notes open in reading mode, or in the mode chosen in Settings. Reading and visual editing draw a note the same way. In a long note the title appears in the top bar once the first heading scrolls away. The book, pencil and `</>` buttons at the top switch between reading, visual editing and Markdown source, and the current mode is highlighted. New notes start in visual editing with the cursor in the title. A note without a level 1 heading (`# Title`) shows its file name as the title below the date. This title is not added to the file. A double-click on an empty part of the toolbar or on its title zooms or minimizes the window, as set for title bars in macOS.

- Visual editing covers headings, paragraphs, lists, checkboxes, quotes and table cells. Tab and Shift+Tab move between table cells. The paragraph menu adds tables, code blocks, callouts and Mermaid diagrams.
- Markdown takes effect while you type: `## `, `- `, `1. `, `- [ ] `, `> `, `---`, ```` ``` ```` and inline marks such as `**bold**`, `` `code` `` and `==highlight==`. Tab and Shift+Tab indent list items. Math, footnotes, `%%comments%%` and a note list after `[[` are not supported in visual editing.
- Drag the edge of an image to resize it, or choose a size in its menu. The width is saved as in Obsidian, for example `![[photo.png|1200]]`. An image can be wider than the text.
- Settings offer three text widths, one to three preview lines in the note list, line numbers in code blocks and wrapping of long code lines. Line numbers are never selected or copied.
- Images and tables can be placed left, center or right. Pressing the selected button again restores the default. Folio saves the placement as a comment before the block, such as `<!-- folio-align: center -->`. Other apps may align the block differently.
- Table column alignment is saved in the Markdown separator row as `:---`, `:---:` or `---:`. The plus menu beside a table adds rows and columns.
- [Obsidian callouts](https://help.obsidian.md/callouts) such as `> [!summary]`, `> [!warning]+` and `> [!tip]-` are supported. Typing `> [!notice]` in an empty paragraph and pressing Return moves into the callout body. Folding a callout in reading mode does not change the file.
- Code blocks are highlighted by language. Without a language, common keywords, strings, comments and numbers are highlighted. `text`, `plain` and unsupported languages use one color.
- The mode menu at the bottom switches to Markdown source. Use it for nested syntax and plugin-specific blocks.

### Slash commands

In visual editing and Markdown source, type `/` at the start of a line or after a space. Keep typing to filter, for example `/table`, and choose with ↑↓ and Return or with the mouse. Esc closes the menu and leaves the typed text. The menu stays closed in code blocks and URLs. It is not available in table cells, quotes and callouts of the visual editor.

After `/link` or `/embed`, type a title or path to choose a note. Folio writes `[[folder/note.md]]` or `![[folder/note.md]]`. An embed shows up to 256 KiB and 100 blocks of the target note. Notes that contain themselves and embeds inside embeds appear as a message or a link instead.

## List and search

- Click an item in the note list and move with ↑↓. After you click into the text or a cell, the arrow keys work there.
- Search vault (⇧⌘F) shows up to three matching lines per note and highlights the query. It lists up to 60 notes.
- Click an image to browse the images of that note with ←→. Double-click or pinch to zoom, and click the background or press Esc to close.
- Leave focus mode with the button at the top left, ⇧⌘R or Esc. While you edit, Esc goes to the editor.

## Spreadsheets

Press ⇧⌘N or the table button at the top and enter a name to create an `.xlsx` file in the current folder. The note list and search results mark files with `MD`, `XLSX` and `HTML` badges.

- Select a cell and type, or double-click to edit. Enter `C5` or `A1:B4` in the address box to move there. Drag a column header's edge to change its width.
- Formulas support arithmetic, powers, comparisons and `SUM`, `AVERAGE`, `MIN`, `MAX`, `COUNT`, `COUNTA`, `ROUND` and `IF`. References to other sheets, named ranges and other functions are not supported.
- Cells can be bold, italic, aligned and shown as numbers, Korean won or percentages. Worksheets can be added and switched at the bottom. Renaming and deleting worksheets is not supported.
- For files created or saved again by another app, Folio keeps the original formatting in the file and edits cell values only. It does not display that formatting, so dates may appear as serial numbers. Parts that cannot be edited safely, such as shared and array formulas, are not saved.
- Changes are saved 750 ms after you stop typing. Folio does not overwrite a file changed elsewhere. You can save a copy or reopen the original. Files can be up to 32 MiB.

## HTML pages

Choose an `.html` or `.htm` file in the list to open it as a full page. Pages are view-only and Folio does not change the file. The page reloads when the file changes.

- Link from a note with `[[report.html]]` or add a card with `![[report.html]]`. Clicking the card opens the full page. The slash commands for links and embeds also offer HTML files.
- HTML files in the attachment folder set in Obsidian, and in the `_files` folders that browsers create for saved pages, are not listed. Links in notes still open them.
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

Folder arrows open and close subfolders. Vertical lines show the depth, and parent folders stay pinned while you scroll. The menu above the note list offers list, gallery and attachment views, sorting by edit date, creation date or title, sort order and date groups. View settings are saved per vault and folder. By default the most recently edited notes come first.

Press ⌘L to find a folder by name or path. Without a query the panel shows the whole tree, and results name the parent folders so that folders with the same name can be told apart.

## Tags

Folio collects `#tags` from the text and the `tags` property of every note and lists them below the folders. Choose a tag to see its notes, or All Tags for every note with a tag. ⌘-click more tags to narrow the list to notes that have all of them. A tag includes the tags nested below it, so `#work` also finds `#work/plan`. Case does not matter. Clicking a tag in a note does the same. Start with `#` in `⌘P` to find a tag and show its notes. In a two-column window the tags are in the menu above the note list. Text in code and numbers such as `#123` are not tags.

## Revision history

Press ⌘H or Revision History below a document to see earlier versions. The list shows the time of each save with the number of added and removed lines, such as `+5 −1`. Use ↑↓ to move between revisions.

- **Markdown** compares the source line by line and marks the characters that changed within a line. **Viewer** draws tables and checklists as in reading mode and colors added and removed blocks. Unchanged parts are folded and open with a click.
- By default you see what changed up to the next revision. Current Version shows everything that changed since then.
- For spreadsheets, Folio compares the values and formulas of changed cells and shows the earlier content as a table.
- Restoring a revision keeps the current content in the history first.
- While you keep typing, Folio makes a new revision every 5 minutes. Settings accept every save or 1 to 60 minutes. Restoring, agents, changes from other apps and large deletions always make one.
- Folio keeps the last 20 revisions of each document. Settings accept 1 to 999. The history is stored only on this Mac.

## Saving and recovery

- Notes are saved 500 ms after you stop typing or when you switch notes. Folio compares the original version again before saving.
- Autosave stops on a conflict. Check the content under Compare and Recover and save a copy. If the original folder is not writable, save to another folder. A note saved on the Mac may not have reached your other devices through iCloud yet.
- In `~/Library/Application Support/Folio/`, `Index` can contain note text for search, `Recovery` unsaved drafts and `History` earlier versions. These files are not encrypted separately. Close and Erase Local Index in the vault menu removes the index, recent notes and pins.
- Do not connect one folder to two sync services at the same time. Files that are not downloaded may be missing from search.
- Folio does not run Obsidian plugins and leaves `.obsidian` and hidden files alone. Plugin-specific syntax and editing of Canvas and Bases files are not supported.
- Documents that are not valid UTF-8 open read-only. Documents over 200,000 UTF-16 code units are edited without syntax highlighting.

## Connecting agents

[CLI and MCP guide](Agents.md) (Korean) covers permissions, the 24 tools, commands, installation and removal. Settings connect Claude Code, Codex, Cursor, Antigravity, Grok and OpenCode. A registration uses the path of the executable inside the bundle. After moving the app, choose Apply Changes… under Agent Connections in Settings.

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
