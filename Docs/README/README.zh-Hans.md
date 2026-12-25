<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio 图标"></p>
<h1 align="center">Folio</h1>
<p align="center">笔记、电子表格和网页，以普通文件的形式放在同一个文件夹中。<br>一款以 Markdown 为先的 macOS 原生应用。</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · 简体中文 · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Folio 中一篇带图片、标注和核对清单的笔记](../../Docs/Images/notes.png)

Folio 将 Mac 上的文件夹作为仓库打开。笔记是 Markdown 文件，电子表格是 Excel 文件，页面是 HTML 文件，因此其他应用仍然可以读取它们。现有的 Obsidian 仓库或 iCloud Drive 文件夹可以直接使用。

## 主要功能

| | |
| --- | --- |
| **Markdown 笔记** | 可以可视化编辑，也可以编辑源码。两种方式读写的是同一个 `.md` 文件。 |
| **Excel 电子表格** | 创建和编辑带公式与格式的真正 `.xlsx` 工作簿。 |
| **HTML 页面** | 在笔记旁以完整页面打开 `.html` 文件。 |
| **Claude Artifact** | 将 Artifact 保存到仓库。Folio 会识别它们，并用 `claude` 徽标标记。 |
| **MCP 服务器** | 让 Claude Code、Codex、Cursor 和其他智能体通过 24 个工具处理你的笔记。 |
| **快速轻巧** | 以 Release 构建测得，空闲时内存约 90 MiB。 |

## Claude Artifact 和 HTML 页面

![以完整页面打开的 HTML Artifact，笔记列表中带有 claude 徽标](../../Docs/Images/artifact.png)

让 Claude 将 Artifact 保存到 Folio，它就会成为仓库中的 `.html` 文件。Folio 读取文件中的元数据，在笔记列表中显示橙色的 `claude` 徽标，并以完整页面打开该 Artifact。你可以在笔记中用 `[[Sales Dashboard.html]]` 链接到它。

在你为某个文件开启许可之前，脚本和网络访问保持关闭。你自己复制进来的旧 Artifact 可能没有元数据，因此不会显示徽标。

## Excel 电子表格

![带公式的预算工作簿](../../Docs/Images/spreadsheet.png)

按 `⇧⌘N` 新建工作簿。它是真正的 Excel 文件，也可以在 Numbers 中打开。Folio 会计算 `SUM`、`AVERAGE`、`IF` 等常用公式。如果工作簿中有无法安全编辑的部分，Folio 会保留原文件。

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
- `⌘H` 比较并恢复早期版本。

![查找标签](../../Docs/Images/tags.png)

## 文件始终属于你

- Folio 保存前会再次检查文件，不会覆盖其他应用所做的更改。
- 笔记、搜索索引和历史记录都保留在你的 Mac 上。Folio 没有账户，也没有云服务。
- 界面提供 29 种语言，并跟随 Mac 的语言。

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
