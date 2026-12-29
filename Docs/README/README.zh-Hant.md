<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio 圖像"></p>
<h1 align="center">Folio</h1>
<p align="center">在原生 macOS App 中撰寫 Markdown 筆記並編輯 Excel 活頁簿（<code>.xlsx</code>）。</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>下載 Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.10">v0.1.10</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · 繁體中文 · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Folio 中一則含圖片、標註框和檢查表的筆記](../../Docs/Images/notes.png)

將 Mac 上的資料夾作為 Folio 保管庫開啟。包括 Obsidian 保管庫或 iCloud Drive 中的筆記，檔案都會留在原處。

## Excel 活頁簿 (`.xlsx`)

從鉛筆選單中選擇新增 Markdown 筆記或 Excel 活頁簿。按 `⇧⌘N` 建立活頁簿，或從筆記所在的列表開啟 `.xlsx` 檔案。在這份季度預算中，儲存格 `E8` 使用 `=SUM(E2:E7)` 加總 6 個類別。變更支出後，總額與百分比會隨之更新。

![Folio 中的 Q4 Budget.xlsx，顯示 E8 的公式與計算出的總額](../../Docs/Images/spreadsheet.png)

[下載範例活頁簿 (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.10/Q4-Budget.xlsx)

在 Folio 建立的活頁簿中，可以新增工作表、調整欄寬、設定儲存格格式，並計算 `SUM`、`AVERAGE` 和 `IF` 等公式。檔案也能在 Excel 和 Numbers 中開啟。選取儲存格範圍，按 `⌘1` 設定格式，或選擇「插入」→「圖表」來製作圖表。

對於其他 App 儲存的活頁簿，Folio 會保留檔案中的原始格式，並只允許編輯儲存格值。Folio 會阻止不安全的儲存，包括修改含共用公式或陣列公式的活頁簿。

## 支援的檔案

| 格式 | 副檔名 | 在 Folio 中 |
| --- | --- | --- |
| Markdown | `.md` | 以視覺方式或 Markdown 原始碼閱讀和編輯筆記。 |
| Excel | `.xlsx` | 建立和編輯含公式及格式的活頁簿。 |
| HTML | `.html`, `.htm` | 檢視網頁。指令碼和網路存取預設關閉。 |
| PDF | `.pdf` | 閱讀、搜尋、縮放，並開啟如 `[[Guide.pdf#page=2]]` 的頁面連結。 |
| JSON | `.json` | 以語法標示和行號閱讀，可切換原始碼與縮排檢視。 |
| CSV | `.csv` | 檢視列與欄。公式保留為文字。 |
| Excel 97–2003 | `.xls` | 使用 macOS 快速查看預覽活頁簿。 |

Markdown 筆記會在 Folio 中開啟。在[**設定 → 檔案開啟方式**](../../Docs/Images/file-opening.png)中，可為其餘 6 種檔案類型（HTML 包括 .html 和 .htm）選擇 Folio 或 Mac 的預設 App。只有 Markdown 和 XLSX 支援編輯。按右鍵點選檔案即可暫時使用另一個 App 開啟。

## 主要功能

| | |
| --- | --- |
| **多個保管庫** | 同時開啟工作與個人資料夾，並在側邊欄切換。 |
| **筆記中的表格** | 拖移以調整列與欄的順序。合併儲存格、對齊文字，並調整填滿顏色、框線顏色與線條寬度。 |
| **Claude Artifact** | 將 Artifact 儲存到儲存庫。Folio 會辨識它們，並以 `claude` 標章標示。 |
| **MCP 伺服器** | 讓 Claude Code、Codex、Cursor 和其他代理程式透過 25 個工具處理你的筆記。 |
| [**依檔案類型搜尋**](../../Docs/Images/file-types.png) | 按 `⌘P` 並輸入 `.` 可查看所有支援的副檔名。輸入 `.xlsx` 可尋找活頁簿。 |

## Claude Artifact 和 HTML 頁面

![以完整頁面打開的 HTML Artifact，筆記列表中有 claude 標章](../../Docs/Images/artifact.png)

請 Claude 將 Artifact 儲存到 Folio，它就會成為儲存庫中的 `.html` 檔案。Folio 讀取檔案中的後設資料，在筆記列表中顯示橘色的 `claude` 標章，並以完整頁面打開該 Artifact。你可以在筆記中用 `[[Sales Dashboard.html]]` 連結到它。

在你允許某個檔案之前，指令碼和網路存取保持關閉。你自行拷貝進來的舊 Artifact 可能沒有後設資料，因此不會顯示標章。

## 代理程式和 MCP

![設定中的代理程式連接](../../Docs/Images/mcp.png)

Folio 內建 MCP 伺服器和命令列工具。在設定中連接 Claude Code、Codex、Cursor、Antigravity、Grok 或 OpenCode，並選擇檔案夾以及是否允許代理程式寫入。

- 搜尋筆記、讀取單一段落、追蹤連結、列出標籤或待辦事項。
- 更改段落、檢查表或試算表儲存格。對現有文字的更改可以先預覽。
- 儲存 Artifact，建立筆記和活頁簿。
- 筆記每次更改前的文字都保留在版本紀錄中。

請參閱[代理程式指南](../../Docs/Agents.md)（韓文）。

## 書寫與尋找

![深色外觀下含 Mermaid 圖表的視覺化編輯](../../Docs/Images/dark.png)

- 輸入時 Markdown 即時生效，輸入 `/` 打開區塊選單。
- 標註框、表格、程式碼區塊和 Mermaid 圖表會顯示在筆記中。
- `⌘P` 尋找筆記，`⌘L` 尋找檔案夾，`⇧⌘F` 搜尋儲存庫中的內文。
- 用 `#標籤` 將筆記分組。在 `⌘P` 中以 `#` 開頭即可尋找標籤。
- `⇧⌘H` 比較並回復較早版本。

![尋找標籤](../../Docs/Images/tags.png)

## 檔案始終屬於你

- Folio 儲存前會再次檢查檔案，不會覆寫其他 App 所做的更改。
- 筆記、搜尋索引和歷史紀錄都留在你的 Mac 上。Folio 沒有帳號，也沒有雲端服務。
- 介面提供 29 種語言，並依照 Mac 的語言顯示。

## 規劃

我們正在探索以下構想，發行日期尚未確定。

- **App 內 AI 代理程式** — 直接在 Folio 中請代理程式尋找相關筆記或提出編輯建議。
- **行動 App** — 在手機上閱讀和編輯筆記。
- **Windows 支援** — 在 Windows 上使用 Folio 開啟保管庫並編輯筆記。

## 下載

[**下載 Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

解壓縮檔案，然後將 Folio 移到「應用程式」檔案夾。需要 macOS 15 或以上版本，以及配備 Apple 晶片的 Mac。此 App 已通過 Apple 公證，有新版本時會通知你。

## 組建

需要 macOS 15 或以上版本、Swift 6.2 或以上版本以及 Xcode。

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` 會產生 `dist/release/Folio.app`。

## 更多

- [指南](../../Docs/Guide.md)（英文）：所有功能、快速鍵和限制
- [參與貢獻](../../AGENTS.md)（英文）：檔案安全與記憶體規則，以及測試方法
- [測試紀錄](../../Docs/Verification.md)（韓文）
