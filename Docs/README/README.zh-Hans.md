<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio 图标"></p>
<h1 align="center">Folio</h1>
<p align="center">在原生 macOS 应用中编写 Markdown 笔记和编辑 Excel 工作簿（<code>.xlsx</code>）。</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>下载 Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.14">v0.1.14</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · 简体中文 · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Folio 中一篇带图片、标注和核对清单的笔记](../../Docs/Images/notes.png)

将 Mac 上的文件夹作为 Folio 保管库打开。包括 Obsidian 保管库或 iCloud Drive 中的笔记在内，文件都会留在原处。

## Excel 工作簿 (`.xlsx`)

从铅笔菜单中选择新建 Markdown 笔记或 Excel 工作簿。按 `⇧⌘N` 创建工作簿，或从笔记所在的列表中打开 `.xlsx` 文件。在这个季度预算中，单元格 `E8` 使用 `=SUM(E2:E7)` 汇总 6 个类别。更改支出后，总计和百分比会随之更新。

![Folio 中的 Q4 Budget.xlsx，显示 E8 的公式和计算出的总计](../../Docs/Images/spreadsheet.png)

[下载示例工作簿 (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.14/Q4-Budget.xlsx)

在 Folio 创建的工作簿中，可以添加工作表、调整列宽、设置单元格格式，并计算 `SUM`、`AVERAGE` 和 `IF` 等公式。文件也可在 Excel 和 Numbers 中打开。选中单元格区域，按 `⌘1` 设置格式，或选择“插入”→“图表”生成图表。

对于其他应用保存的工作簿，Folio 会保留文件中的原有格式，仅允许编辑单元格值。Folio 会阻止不安全的保存，包括对含共享公式或数组公式的工作簿所做的修改。

## 支持的文件

| 格式 | 扩展名 | 在 Folio 中 |
| --- | --- | --- |
| Markdown | `.md` | 以可视化方式或 Markdown 源码阅读和编辑笔记。 |
| Excel | `.xlsx` | 创建和编辑带公式及格式的工作簿。 |
| HTML | `.html`, `.htm` | 查看网页。脚本和网络访问默认关闭。 |
| PDF | `.pdf` | 阅读、搜索、缩放，并打开如 `[[Guide.pdf#page=2]]` 的页面链接。 |
| JSON | `.json` | 通过语法高亮和行号阅读，可在源码和缩进视图之间切换。 |
| CSV | `.csv` | 查看行和列。公式保留为文本。 |
| Excel 97–2003 | `.xls` | 使用 macOS 快速查看预览工作簿。 |

Markdown 笔记在 Folio 中打开。在[**设置 → 文件打开方式**](../../Docs/Images/file-opening.png)中，可为其余 6 种文件类型（HTML 包括 .html 和 .htm）选择 Folio 或 Mac 的默认 App。只有 Markdown 和 XLSX 支持编辑。右键点按文件可临时使用另一个 App 打开。

## 主要功能

| | |
| --- | --- |
| **多个保管库** | 同时打开工作和个人文件夹，并在边栏中切换。 |
| **笔记中的表格** | 拖动以调整行和列的顺序。合并单元格、对齐文本，并调整填充色、边框颜色和线宽。 |
| **Claude Artifact** | 将 Artifact 保存到仓库。Folio 会识别它们，并用 `claude` 徽标标记。 |
| **MCP 服务器** | 让 Claude Code、Codex、Cursor 和其他智能体通过 25 个工具处理你的笔记。 |
| [**按文件类型搜索**](../../Docs/Images/file-types.png) | 按 `⌘P` 并输入 `.` 查看所有支持的扩展名。输入 `.xlsx` 可查找工作簿。 |

## Claude Artifact 和 HTML 页面

![以完整页面打开的 HTML Artifact，笔记列表中带有 claude 徽标](../../Docs/Images/artifact.png)

让 Claude 将 Artifact 保存到 Folio，它就会成为仓库中的 `.html` 文件。Folio 读取文件中的元数据，在笔记列表中显示橙色的 `claude` 徽标，并以完整页面打开该 Artifact。你可以在笔记中用 `[[Sales Dashboard.html]]` 链接到它。

在你为某个文件开启许可之前，脚本和网络访问保持关闭。你自己复制进来的旧 Artifact 可能没有元数据，因此不会显示徽标。

## 智能体和 MCP

![设置中的智能体连接](../../Docs/Images/mcp.png)

Folio 内置 MCP 服务器和命令行工具。在设置中连接 Claude Code、Codex、Cursor、Antigravity、Grok 或 OpenCode，并选择文件夹以及是否允许智能体写入。

- 搜索笔记、读取单个小节、跟随链接、列出标签或任务。
- 更改小节、核对清单或电子表格单元格。对现有文本的更改可以先预览。
- 保存 Artifact，新建笔记和工作簿。
- 笔记每次更改前的文本都保留在版本历史中。

请参阅[智能体指南](../../Docs/Agents.md)（韩语）。

## 书写与查找

![深色外观下带 Mermaid 图表的可视化编辑](../../Docs/Images/dark.png)

- 输入时 Markdown 即时生效，输入 `/` 打开块菜单。
- 标注、表格、代码块和 Mermaid 图表显示在笔记中。
- `⌘P` 查找笔记，`⌘L` 查找文件夹，`⇧⌘F` 搜索仓库中的正文。
- 用 `#标签` 归类笔记。在 `⌘P` 中以 `#` 开头即可查找标签。
- `⇧⌘H` 比较并恢复早期版本。

![查找标签](../../Docs/Images/tags.png)

## 文件始终属于你

- Folio 保存前会再次检查文件，不会覆盖其他应用所做的更改。
- 笔记、搜索索引和历史记录都保留在你的 Mac 上。Folio 没有账户，也没有云服务。
- 界面提供 29 种语言，并跟随 Mac 的语言。

## 路线图

我们正在探索以下想法，发布日期尚未确定。

- **应用内 AI 智能体** — 直接在 Folio 中让智能体查找相关笔记或提出编辑建议。
- **移动应用** — 在手机上阅读和编辑笔记。
- **Windows 支持** — 在 Windows 上使用 Folio 打开保管库并编辑笔记。

## 下载

[**下载 Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

解压文件，然后将 Folio 移到“应用程序”文件夹。需要 macOS 15 或更高版本，以及搭载 Apple 芯片的 Mac。该 App 已通过 Apple 公证，有新版本时会通知你。

## 构建

需要 macOS 15 或更高版本、Swift 6.2 或更高版本以及 Xcode。

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` 会生成 `dist/release/Folio.app`。

## 更多

- [指南](../../Docs/Guide.md)（英文）：全部功能、快捷键和限制
- [参与贡献](../../AGENTS.md)（英文）：文件安全与内存规则，以及测试方法
- [测试记录](../../Docs/Verification.md)（韩语）
