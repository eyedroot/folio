# Folio: Guide for Coding Agents

Korean translation: [AGENTS.ko.md](AGENTS.ko.md). This file is the source. Edit it first, then bring the translation in line in the same change.

## Product goal

Folio is a native macOS note app meant to replace Obsidian for daily use. It is fast, uses little memory, and keeps notes, spreadsheets and diagrams in one place.

Decide trade-offs in this order:

1. **The user's files are safe.** Never lose or silently rewrite content.
2. **Markdown first.** Notes are plain UTF-8 `.md` files that open in Obsidian and any other editor. Every feature must have a readable form in Markdown or in a standard file format.
3. **Speed and memory.** A feature that slows typing or grows idle memory is not finished.
4. **Native look.** Apple Notes on macOS 26 is the design reference.

Out of scope unless the user asks: a Folio cloud service, syncing with the Apple Notes database, running Obsidian plugins, and editing Canvas or Bases files.

## Commands

| Task | Command |
| --- | --- |
| Debug build and all tests | `make test` |
| One suite | `swift test --filter SheetGridTests` |
| Quick tests and the slow tests changed on this branch | `make check` |
| Format check (strict), script, plist and translation check | `make lint` |
| Apply formatting | `xcrun swift-format format -i <files>` |
| Script tests | `python3 -B -m unittest discover -s Tests/Scripts` |
| Release app at `dist/release/Folio.app` | `make build` |
| Release app plus CLI and MCP smoke test | `make smoke` |
| Search and indexing benchmark, 10,000 notes | `make benchmark` |

Set `JOBS=4` to change build parallelism. The project needs macOS 15 or later, Swift 6.2 or later and Xcode. AppKit types from the macOS 27 SDK are used behind `#available`.

Optional environment variables for tests:

- `FOLIO_SNAPSHOTS=<folder>` writes PNG captures of the windows that tests render.
- `FOLIO_XLSX_SAMPLES=<folder>` runs the workbook compatibility test on files saved by other apps.
- `FOLIO_TEST_CLI=<path>` points to the bundled `folio` helper.
- `FOLIO_BENCHMARK=<count>` enables the performance tests.

## Modules

| Module | Responsibility |
| --- | --- |
| `FolioStrings` | Interface text: `L(…)`, the language setting and one `.strings` file per language |
| `FolioCore` | File coordination and edit locks, SQLite index, Markdown parsing, links, revision history, text diff |
| `FolioSheets` | Cell and format model, formula calculation, XLSX reading and writing |
| `FolioEditor` | `NSTextView` editors, input composition, slash menu, Markdown editing commands |
| `FolioApp` | SwiftUI windows, workspace state, shortcuts, spreadsheet grid, Mermaid worker process |
| `FolioPanels`, `FolioPicker` | File selection in a separate process |
| `FolioAgent`, `FolioCLI` | MCP server, command line tool, agent registration |

`FolioCore` and `FolioSheets` do not import AppKit or SwiftUI. Keep file and parsing rules there so they can be tested without a window.

## File safety

- Write through `Vault`. It compares the version read earlier with the file on disk and refuses to overwrite an external change. Do not write to a vault with `FileManager` or `Data.write`.
- A save records the previous content in `NoteHistory` first. Only an editor that continues its own text may pass `continuing`, which leaves out saves within the chosen interval. Restoring a revision, an agent's change, a change from another app and a large deletion always record.
- Preserve bytes the user did not edit: line endings, YAML front matter, callout case, comments and unknown syntax.
- New file names are created in NFC. Compare paths with Unicode normalization in mind, because macOS and iCloud can return NFD.
- Leave `.obsidian` and hidden files alone except for Folio’s own `.folio/settings-<UUID>.json` files, managed through `Vault`.
- `.xlsx` must be a real Open XML workbook. Never save CSV under that extension. When a workbook has parts Folio cannot edit safely, such as shared or array formulas, refuse the edit and keep the original.
- Folio data outside the vault lives in `~/Library/Application Support/Folio/`: `Index`, `Recovery` and `History`.

## Memory and speed

Targets, measured on a Release build with a 10,000-note vault:

- Idle at or below 120 MiB, counting the main process, its helpers and WebKit processes. An open HTML page is measured separately.
- Switching notes within 50 ms (p95).
- Memory settles when the user keeps switching documents. It must not grow with the number of documents opened.

Rules that came from measured regressions:

- **Long lists.** Do not put the note list in a `LazyVStack` with `scrollTo`. It keeps every row it passes, which cost about 300 MiB in a large vault. `NoteList` builds only the rows near the viewport.
- **Large canvases.** Do not draw in a view as large as its document. `SheetGridCanvas` stays the size of the viewport.
- **Spreadsheet cells.** Draw visible cells in AppKit. Do not create one SwiftUI view per cell.
- **Text views.** Every `NSViewRepresentable` that owns an `NSTextView` calls `releaseTextSystem()` from `dismantleNSView`. AppKit otherwise leaks the text container and, on macOS 27, the selection manager.
- **WebKit.** The main process creates a `WKWebView` only while an HTML page is open as the current document (`WebPageController`). Embeds show a card. Mermaid runs in a worker process that exits when idle. Do not add other uses without measuring the cost and agreeing on it.
- **Heavy work.** Parse, diff, index and decode off the main actor, and check for cancellation before publishing the result.

Check memory after changing a list, an editor, the grid or a cache:

1. Run `swift test --filter MemoryLifetimeTests`. It switches documents repeatedly, checks that closed ones are released and that the footprint settles.
2. For a list or canvas change, measure a Release build with a large synthetic vault. `Scripts/memory_fixture.py` creates one and `Scripts/measure_memory.py <pid> --seconds 60 --idle-after 30` samples all related processes.
3. Report active and idle numbers separately, and WebKit separately from the rest.

When growth appears, compare `heap -s <pid>` at two points and follow `leaks --trace=<address> <pid>`. AppKit drains its autorelease pool only when an event arrives, so a test without events can look like a leak.

## HTML pages

- An HTML file in the vault is untrusted. Scripts and network access stay off until the user allows them for that file. If the blocking rules cannot be installed, do not load the page.
- Links never replace the page. Vault files open in Folio and web addresses in the browser. A script can imitate a click, so ask first when scripts are allowed.
- `WebPageTests` counts real connections to a local listener. Keep the case that allows the network, because it proves the counter works.

## Editor behavior to protect

- **Hangul composition.** Never replace text, move the selection or restyle while `hasMarkedText()` is true. Test with marked text, not only with committed text.
- **Three modes.** Reading, visual editing and Markdown source show the same file. An edit command must work in both editing modes or be clearly unavailable.
- **Undo.** One user action is one undo step, and focus stays where the user was typing.
- **Shortcuts.** Add an action to `FolioAction` with a default key. That puts it in the menu, the key monitor and the settings list. Check for conflicts with system keys.
- **Slash menu.** It stays closed in code, URLs and paths.

## Interface

- Before any UI work, including design, implementation and review, read [DESIGN.md](DESIGN.md) and follow its design and verification guidelines.
- Support light and dark appearance, two and three columns, and a window 840 points wide.
- Use the accent color from `Preferences.tint`, `Preferences.typography` for document text, `interfaceFont(_:weight:)` for interface text, and system colors for separators.
- Reading mode and visual editing use the same views (`NoteText`, `TextBlockRow` and the block views), so a note looks the same in both. `InteractionTests` compares the drawn pages.
- Give small controls room with `hitTarget(_:)`, and keep column edges draggable from both sides.
- Write interface text in English as `L("…")` and add it to every file in `Sources/FolioStrings/Languages`. `python3 Scripts/strings.py` lists missing keys, and `make lint` runs it. Put values in the text as `\(value)` instead of joining strings, because word order differs. Avoid plural forms, for example `Notes: \(count)`. Use the term macOS uses in each language. Never save a translated text as a setting. Dates and numbers use `Language.locale`.
- Give icon-only buttons a help text and an accessibility label.
- Look at a rendered capture before calling interface work done. A passing build does not show that a view draws.

## Tests

- Test behavior the user or caller relies on. A test must fail when that behavior is removed.
- `FolioCoreTests`, `FolioSheetsTests`, `FolioEditorTests` and `FolioAgentTests` cover each module. `FolioAppTests` renders real windows and needs a logged-in graphical session.
- Test windows open with `orderBackOnBuiltInDisplay()` so they stay off an external display in use.
- Tests use temporary folders and separate `UserDefaults` domains. Never point a test, a benchmark or a manual check at the user's own vault or iCloud originals.
- For a manual check, copy the app and give it another bundle identifier, so the installed app's settings and index stay untouched. Quit only the processes you started.

## Code style

- `swift-format` in strict mode decides formatting. Swift 6 language mode is on, so fix concurrency errors by correcting isolation, not with `nonisolated(unsafe)`.
- Prefer the simplest change that fits the existing structure. Avoid new layers, unrelated refactoring and new dependencies.
- Comment only on reasons the code cannot show, such as a platform defect, an invariant or a measured limit. Do not cite line numbers in comments or docs.
- A new dependency needs a pinned version in `Package.swift` and its license in `Scripts/bundle.sh`.

## Finishing a change

1. Run the tests that cover the change while you work on it, and `make lint` at the end. Do not repeat the whole suite for each edit.
   - Run `make check` before you start the next feature on the same branch. Skip it when the branch has only one. Name slow tests that cover the change but were not edited: `make check TESTS='Toolbar|Sidebar'`.
   - Run `make test` once before a pull request and before a release. After a failure, fix it and run the failed tests and those for the fix. Repeat the whole suite only when the fix reaches beyond them.
   - Do not edit the sources while tests run in the same folder. Say which of these steps ran, and on which state of the code.
2. Run `make smoke` if the CLI, MCP server, bundle or file handling changed.
3. Update `Docs/Guide.md` and `Docs/Guide.ko.md` together when user-visible behavior changes. `README.md` is the source of the 28 translations in `Docs/README`, so change all of them with it. `ReadmeScreenshotTests` and `Scripts/readme_images.py` make its pictures. Record measurements in `Docs/Verification.md`.
4. State separately what was built, what tests passed, what was observed in a running app and what remains unverified.
5. Commit or push only when the user asks.
