<p align="center"><img src="Resources/Folio-Mint.svg" width="112" alt="Folio icon"></p>
<h1 align="center">Folio</h1>
<p align="center">Write Markdown notes and edit Excel workbooks (<code>.xlsx</code>) in one native macOS app.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Download Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.10">v0.1.10</a> · macOS 15+ · Apple silicon</p>

<p align="center">English · <a href="Docs/README/README.ko.md">한국어</a> · <a href="Docs/README/README.ja.md">日本語</a> · <a href="Docs/README/README.zh-Hans.md">简体中文</a> · <a href="Docs/README/README.zh-Hant.md">繁體中文</a> · <a href="Docs/README/README.es.md">Español</a> · <a href="Docs/README/README.fr.md">Français</a> · <a href="Docs/README/README.de.md">Deutsch</a> · <a href="Docs/README/README.it.md">Italiano</a> · <a href="Docs/README/README.pt-BR.md">Português (Brasil)</a> · <a href="Docs/README/README.pt-PT.md">Português (Portugal)</a> · <a href="Docs/README/README.nl.md">Nederlands</a> · <a href="Docs/README/README.sv.md">Svenska</a> · <a href="Docs/README/README.da.md">Dansk</a> · <a href="Docs/README/README.nb.md">Norsk bokmål</a> · <a href="Docs/README/README.fi.md">Suomi</a> · <a href="Docs/README/README.pl.md">Polski</a> · <a href="Docs/README/README.cs.md">Čeština</a> · <a href="Docs/README/README.hu.md">Magyar</a> · <a href="Docs/README/README.ro.md">Română</a> · <a href="Docs/README/README.uk.md">Українська</a> · <a href="Docs/README/README.ru.md">Русский</a> · <a href="Docs/README/README.el.md">Ελληνικά</a> · <a href="Docs/README/README.tr.md">Türkçe</a> · <a href="Docs/README/README.vi.md">Tiếng Việt</a> · <a href="Docs/README/README.th.md">ไทย</a> · <a href="Docs/README/README.id.md">Bahasa Indonesia</a> · <a href="Docs/README/README.ms.md">Bahasa Melayu</a> · <a href="Docs/README/README.hi.md">हिन्दी</a></p>

![A note in Folio with a picture, a callout and a checklist](Docs/Images/notes.png)

Open a folder on your Mac as a Folio vault. Your files stay where they are, including notes in an Obsidian vault or iCloud Drive.

## Excel workbooks (`.xlsx`)

Use the pencil menu to choose a Markdown note or an Excel workbook. Press `⇧⌘N` to create a workbook or open an `.xlsx` file from the same list as your notes. In this quarterly budget, cell `E8` adds up six categories with `=SUM(E2:E7)`. Change an expense and the total and percentages update.

![Q4 Budget.xlsx in Folio with the formula for E8 and the calculated total](Docs/Images/spreadsheet.png)

[Download the sample workbook (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.10/Q4-Budget.xlsx)

In workbooks you create in Folio, you can add sheets, resize columns, format cells and calculate formulas such as `SUM`, `AVERAGE` and `IF`. The files also open in Excel and Numbers. Select a range and press `⌘1` to format it, or choose Insert → Chart to plot the data.

For workbooks saved by other apps, Folio preserves the original formatting in the file and limits edits to cell values. It blocks unsafe saves, including changes to workbooks with shared or array formulas.

## Supported files

| Format | Extensions | In Folio |
| --- | --- | --- |
| Markdown | `.md` | Read and edit notes visually or as Markdown source. |
| Excel | `.xlsx` | Create and edit workbooks with formulas and formatting. |
| HTML | `.html`, `.htm` | View pages. Scripts and network access are off by default. |
| PDF | `.pdf` | Read, search, zoom and follow links to a page such as `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Read with syntax highlighting and line numbers. Switch between source and indented views. |
| CSV | `.csv` | View rows and columns. Formulas stay as text. |
| Excel 97–2003 | `.xls` | Preview the workbook with macOS Quick Look. |

Markdown notes open in Folio. In [**Settings → File Opening**](Docs/Images/file-opening.png), choose Folio or the Mac’s default app for each of the other 6 file types (HTML includes both `.html` and `.htm`). Only Markdown and XLSX support editing. Right-click a file in the list to use the other app once.

## Highlights

| | |
| --- | --- |
| **Multiple vaults** | Keep work and personal folders open together and switch between them in the sidebar. |
| **Tables in notes** | Drag to reorder rows and columns. Merge cells, align text and adjust fills, border colors and line widths. |
| **Claude artifacts** | Save artifacts to the vault. Folio recognizes them and marks them with a `claude` badge. |
| **MCP server** | Let Claude Code, Codex, Cursor and other agents work with your notes through 25 tools. |
| [**Search by file type**](Docs/Images/file-types.png) | Press `⌘P` and type `.` to see all supported extensions. Enter `.xlsx` to find workbooks. |

## Claude artifacts and HTML pages

![An HTML artifact open as a full page, with a claude badge in the note list](Docs/Images/artifact.png)

Ask Claude to save an artifact to Folio and it becomes an `.html` file in your vault. Folio reads the metadata in the file, shows an orange `claude` badge in the note list and opens the artifact as a full page. You can link to it from a note with `[[Sales Dashboard.html]]`.

Scripts and network access are off until you allow them for a file. An older artifact that you copy in yourself may have no metadata and therefore no badge.

## Agents and MCP

![Agent connections in Settings](Docs/Images/mcp.png)

Folio includes an MCP server and a command line tool. Connect Claude Code, Codex, Cursor, Antigravity, Grok or OpenCode in Settings, and choose the folder and whether the agent may write.

- Search notes, read one section, follow links and list tags or tasks.
- Change a section, a checklist or spreadsheet cells. Changes to existing text can be previewed first.
- Save artifacts and create notes and workbooks.
- The text before each change to a note stays in the revision history.

See the [agent guide](Docs/Agents.md) (Korean).

## Writing and finding

![Visual editing with a Mermaid diagram in dark appearance](Docs/Images/dark.png)

- Markdown takes effect while you type, and `/` opens a menu of blocks.
- Callouts, tables, code blocks and Mermaid diagrams appear in the note.
- `⌘P` finds notes, `⌘L` finds folders and `⇧⌘F` searches the text of the vault.
- `#tags` group notes. Start with `#` in `⌘P` to find a tag.
- `⇧⌘H` compares and restores earlier versions.

![Finding a tag](Docs/Images/tags.png)

## Your files stay yours

- Folio checks a file again before saving and does not overwrite a change from another app.
- Notes, search index and history stay on your Mac. Folio has no account and no cloud service.
- The interface is available in 29 languages and follows the language of your Mac.

## Roadmap

We're exploring the following ideas. Release dates have not been set.

- **In-app AI agents.** Ask an agent to find related notes or suggest edits directly in Folio.
- **Mobile app.** Read and edit your notes on your phone.
- **Windows support.** Open your vault and edit notes in Folio on Windows.

## Download

[**Download Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Unzip the file and move Folio to the Applications folder. You need macOS 15 or later and a Mac with Apple silicon. The app is notarized by Apple and tells you when a new version is available.

## Build

You need macOS 15 or later, Swift 6.2 or later and Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` creates `dist/release/Folio.app`.

## More

- [Guide](Docs/Guide.md): all features, shortcuts and limits
- [Contributing](AGENTS.md): rules for file safety and memory, and how to test
- [Test record](Docs/Verification.md) (Korean)
