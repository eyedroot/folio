<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folioのアイコン"></p>
<h1 align="center">Folio</h1>
<p align="center">Markdownメモの作成とExcelブック（<code>.xlsx</code>）の編集ができるmacOSネイティブアプリ。</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Folioをダウンロード</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.14">v0.1.14</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · 日本語 · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![画像、コールアウト、チェックリストがあるFolioのメモ](../../Docs/Images/notes.png)

MacのフォルダをFolioの保管庫として開きます。Obsidianの保管庫やiCloud Driveのメモを含め、ファイルは元の場所に残ります。

## Excelブック (`.xlsx`)

鉛筆のメニューからMarkdownメモまたはExcelブックを選べます。`⇧⌘N`でブックを作成するか、メモと同じ一覧から`.xlsx`ファイルを開きます。この四半期予算では、セル`E8`が`=SUM(E2:E7)`で6項目を合計します。支出を変更すると合計と割合も更新されます。

![Folioで開いたQ4 Budget.xlsxのE8の数式と計算された合計](../../Docs/Images/spreadsheet.png)

[サンプルのブックをダウンロード (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.14/Q4-Budget.xlsx)

Folioで作成したブックでは、シートの追加、列幅の変更、セルの書式設定、`SUM`、`AVERAGE`、`IF`などの数式の計算ができます。ファイルはExcelやNumbersでも開けます。範囲を選択して`⌘1`を押すとセルの書式を設定できます。「挿入」→「チャート」で選択範囲からグラフを作成できます。

他のアプリで保存したブックは元の書式をファイルに保持し、編集はセルの値に限られます。共有数式や配列数式を含むブックへの変更など、安全でない保存はブロックします。

## 対応ファイル

| 形式 | 拡張子 | Folioでの操作 |
| --- | --- | --- |
| Markdown | `.md` | メモをビジュアルまたはMarkdownソースで読み書きできます。 |
| Excel | `.xlsx` | 数式と書式を使ってブックを作成、編集できます。 |
| HTML | `.html`, `.htm` | ページを表示します。スクリプトとネットワークアクセスは標準でオフです。 |
| PDF | `.pdf` | 読み取り、検索、拡大縮小や、`[[Guide.pdf#page=2]]`のようなページへのリンクを開けます。 |
| JSON | `.json` | 構文の色分けと行番号付きで読み、ソース表示とインデント表示を切り替えられます。 |
| CSV | `.csv` | 行と列を表示します。数式はテキストのままです。 |
| Excel 97–2003 | `.xls` | macOSのクイックルックでブックをプレビューします。 |

MarkdownメモはFolioで開きます。[**設定 → ファイルを開く**](../../Docs/Images/file-opening.png)で、ほかの6種類のファイル形式（HTMLは .html と .htm を含む）ごとにFolioまたはMacのデフォルトアプリを選べます。編集できるのはMarkdownとXLSXのみです。ファイルを右クリックすると、別のアプリで一度だけ開けます。

## 主な機能

| | |
| --- | --- |
| **複数の保管庫** | 仕事用と個人用のフォルダを同時に開き、サイドバーで切り替えられます。 |
| **メモ内の表** | ドラッグで行と列の順序を変更できます。セルの結合、文字の配置、塗りつぶし、罫線の色と太さを調整できます。 |
| **Claudeのアーティファクト** | アーティファクトを保管庫に保存できます。Folioはそれを認識して`claude`バッジを付けます。 |
| **MCPサーバ** | Claude Code、Codex、Cursorなどのエージェントが、25のツールでメモを扱えます。 |
| [**ファイル形式で検索**](../../Docs/Images/file-types.png) | `⌘P`を押して`.`を入力すると対応する拡張子が表示されます。`.xlsx`を入力するとブックを検索できます。 |

## ClaudeのアーティファクトとHTMLページ

![ページ全体で開いたHTMLアーティファクトと、メモ一覧のclaudeバッジ](../../Docs/Images/artifact.png)

ClaudeにアーティファクトをFolioへ保存するよう頼むと、保管庫内の`.html`ファイルになります。Folioはファイルのメタデータを読み取り、メモ一覧にオレンジ色の`claude`バッジを表示して、アーティファクトをページ全体で開きます。メモからは`[[Sales Dashboard.html]]`でリンクできます。

スクリプトとネットワークアクセスは、ファイルごとに許可するまでオフです。自分でコピーした古いアーティファクトにはメタデータがない場合があり、その場合はバッジが付きません。

## エージェントとMCP

![設定のエージェント接続](../../Docs/Images/mcp.png)

FolioにはMCPサーバとコマンドラインツールが含まれています。設定でClaude Code、Codex、Cursor、Antigravity、Grok、OpenCodeを接続し、フォルダと、エージェントに書き込みを許可するかどうかを選びます。

- メモの検索、セクションひとつの読み取り、リンクの追跡、タグやタスクの一覧表示ができます。
- セクション、チェックリスト、スプレッドシートのセルを変更できます。既存のテキストへの変更は、先にプレビューできます。
- アーティファクトを保存し、メモやブックを作成します。
- メモを変更するたびに、変更前のテキストが変更履歴に残ります。

[エージェントガイド](../../Docs/Agents.md)（韓国語）をご覧ください。

## 書くことと探すこと

![ダークモードで、Mermaidの図があるビジュアル編集](../../Docs/Images/dark.png)

- 入力しながらMarkdownが反映され、`/`でブロックのメニューが開きます。
- コールアウト、表、コードブロック、Mermaidの図がメモ内に表示されます。
- `⌘P`でメモを、`⌘L`でフォルダを探し、`⇧⌘F`で保管庫の本文を検索します。
- `#タグ`でメモをまとめます。`⌘P`で`#`から入力するとタグを探せます。
- `⇧⌘H`で以前のバージョンを比較し、復元します。

![タグの検索](../../Docs/Images/tags.png)

## ファイルはあなたのもの

- Folioは保存前にファイルをもう一度確認し、ほかのアプリによる変更を上書きしません。
- メモ、検索索引、履歴はMac内に残ります。Folioにはアカウントもクラウドサービスもありません。
- インターフェイスは29の言語に対応し、Macの言語に従います。

## ロードマップ

以下のアイデアを検討しています。リリース日は決まっていません。

- **アプリ内のAIエージェント** — Folio内で関連するメモの検索や修正案の作成をエージェントに依頼する機能
- **モバイルアプリ** — スマートフォンでメモを読んだり編集したりできるアプリ
- **Windows対応** — Windows版Folioで保管庫を開いてメモを編集する機能

## ダウンロード

[**Folioをダウンロード**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

ファイルを展開し、Folioをアプリケーションフォルダに移動します。macOS 15以降と、Appleシリコンを搭載したMacが必要です。Appleの公証を受けたアプリで、新しいバージョンがあるとお知らせします。

## ビルド

macOS 15以降、Swift 6.2以降、Xcodeが必要です。

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build`は`dist/release/Folio.app`を作成します。

## 詳細情報

- [ガイド](../../Docs/Guide.md)（英語）：すべての機能、ショートカット、制限事項
- [コントリビューション](../../AGENTS.md)（英語）：ファイルの安全とメモリに関するルール、テスト方法
- [テスト記録](../../Docs/Verification.md)（韓国語）
