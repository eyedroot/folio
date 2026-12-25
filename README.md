<p align="center"><img src="Resources/Folio-Mint.svg" width="112" alt="Folio icon"></p>
<h1 align="center">Folio</h1>
<p align="center">Notes, spreadsheets and web pages in one folder of ordinary files.<br>A native, Markdown-first app for macOS.</p>

<p align="center">English · <a href="Docs/README/README.ko.md">한국어</a> · <a href="Docs/README/README.ja.md">日本語</a> · <a href="Docs/README/README.zh-Hans.md">简体中文</a> · <a href="Docs/README/README.zh-Hant.md">繁體中文</a> · <a href="Docs/README/README.es.md">Español</a> · <a href="Docs/README/README.fr.md">Français</a> · <a href="Docs/README/README.de.md">Deutsch</a> · <a href="Docs/README/README.it.md">Italiano</a> · <a href="Docs/README/README.pt-BR.md">Português (Brasil)</a> · <a href="Docs/README/README.pt-PT.md">Português (Portugal)</a> · <a href="Docs/README/README.nl.md">Nederlands</a> · <a href="Docs/README/README.sv.md">Svenska</a> · <a href="Docs/README/README.da.md">Dansk</a> · <a href="Docs/README/README.nb.md">Norsk bokmål</a> · <a href="Docs/README/README.fi.md">Suomi</a> · <a href="Docs/README/README.pl.md">Polski</a> · <a href="Docs/README/README.cs.md">Čeština</a> · <a href="Docs/README/README.hu.md">Magyar</a> · <a href="Docs/README/README.ro.md">Română</a> · <a href="Docs/README/README.uk.md">Українська</a> · <a href="Docs/README/README.ru.md">Русский</a> · <a href="Docs/README/README.el.md">Ελληνικά</a> · <a href="Docs/README/README.tr.md">Türkçe</a> · <a href="Docs/README/README.vi.md">Tiếng Việt</a> · <a href="Docs/README/README.th.md">ไทย</a> · <a href="Docs/README/README.id.md">Bahasa Indonesia</a> · <a href="Docs/README/README.ms.md">Bahasa Melayu</a> · <a href="Docs/README/README.hi.md">हिन्दी</a></p>

![A note in Folio with a picture, a callout and a checklist](Docs/Images/notes.png)

Folio opens a folder on your Mac as a vault. Notes are Markdown files, spreadsheets are Excel files and pages are HTML files, so every other app can still read them. An existing Obsidian vault or an iCloud Drive folder works as it is.

## Highlights

| | |
| --- | --- |
| **Markdown notes** | Edit visually or in the source. Both read and write the same `.md` file. |
| **Excel spreadsheets** | Create and edit real `.xlsx` workbooks with formulas and formats. |
| **HTML pages** | Open `.html` files as full pages next to your notes. |
| **Claude artifacts** | Save artifacts to the vault. Folio recognizes them and marks them with a `claude` badge. |
| **MCP server** | Let Claude Code, Codex, Cursor and other agents work with your notes through 24 tools. |
| **Fast and light** | About 90 MiB of memory when idle, measured with a Release build. |

## Claude artifacts and HTML pages

![An HTML artifact open as a full page, with a claude badge in the note list](Docs/Images/artifact.png)

Ask Claude to save an artifact to Folio and it becomes an `.html` file in your vault. Folio reads the metadata in the file, shows an orange `claude` badge in the note list and opens the artifact as a full page. You can link to it from a note with `[[Sales Dashboard.html]]`.

Scripts and network access are off until you allow them for a file. An older artifact that you copy in yourself may have no metadata and therefore no badge.

## Excel spreadsheets

![A budget workbook with formulas](Docs/Images/spreadsheet.png)

Press `⇧⌘N` to create a workbook. It is a real Excel file that also opens in Numbers. Folio calculates common formulas such as `SUM`, `AVERAGE` and `IF`. If a workbook has parts that cannot be edited safely, Folio keeps the original.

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
- `⌘H` compares and restores earlier versions.

![Finding a tag](Docs/Images/tags.png)

## Your files stay yours

- Folio checks a file again before saving and does not overwrite a change from another app.
- Notes, search index and history stay on your Mac. Folio has no account and no cloud service.
- The interface is available in 29 languages and follows the language of your Mac.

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
