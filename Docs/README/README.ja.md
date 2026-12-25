<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folioのアイコン"></p>
<h1 align="center">Folio</h1>
<p align="center">メモ、スプレッドシート、Webページを、ふつうのファイルとしてひとつのフォルダに。<br>Markdownを第一に考えた、macOSのネイティブアプリです。</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · 日本語 · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![画像、コールアウト、チェックリストがあるFolioのメモ](../../Docs/Images/notes.png)

FolioはMac上のフォルダを保管庫として開きます。メモはMarkdownファイル、スプレッドシートはExcelファイル、ページはHTMLファイルなので、ほかのアプリでもそのまま読めます。既存のObsidianの保管庫やiCloud Driveのフォルダもそのまま使えます。

## 主な機能

| | |
| --- | --- |
| **Markdownメモ** | ビジュアル編集でも、ソースでも編集できます。どちらも同じ`.md`ファイルを読み書きします。 |
| **Excelスプレッドシート** | 数式と書式を備えた本物の`.xlsx`ブックを作成し、編集できます。 |
| **HTMLページ** | `.html`ファイルを、メモの隣でページ全体として開きます。 |
| **Claudeのアーティファクト** | アーティファクトを保管庫に保存できます。Folioはそれを認識して`claude`バッジを付けます。 |
| **MCPサーバ** | Claude Code、Codex、Cursorなどのエージェントが、24のツールでメモを扱えます。 |
| **高速で軽量** | Releaseビルドでの測定で、アイドル時のメモリは約90 MiBです。 |

## ClaudeのアーティファクトとHTMLページ

![ページ全体で開いたHTMLアーティファクトと、メモ一覧のclaudeバッジ](../../Docs/Images/artifact.png)

ClaudeにアーティファクトをFolioへ保存するよう頼むと、保管庫内の`.html`ファイルになります。Folioはファイルのメタデータを読み取り、メモ一覧にオレンジ色の`claude`バッジを表示して、アーティファクトをページ全体で開きます。メモからは`[[Sales Dashboard.html]]`でリンクできます。

スクリプトとネットワークアクセスは、ファイルごとに許可するまでオフです。自分でコピーした古いアーティファクトにはメタデータがない場合があり、その場合はバッジが付きません。

## Excelスプレッドシート

![数式を使った予算のブック](../../Docs/Images/spreadsheet.png)

`⇧⌘N`を押すとブックを作成します。Numbersでも開ける本物のExcelファイルです。Folioは`SUM`、`AVERAGE`、`IF`などのよく使う数式を計算します。ブックに安全に編集できない部分がある場合、Folioは元のファイルをそのまま残します。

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
- `⌘H`で以前のバージョンを比較し、復元します。

![タグの検索](../../Docs/Images/tags.png)

## ファイルはあなたのもの

- Folioは保存前にファイルをもう一度確認し、ほかのアプリによる変更を上書きしません。
- メモ、検索索引、履歴はMac内に残ります。Folioにはアカウントもクラウドサービスもありません。
- インターフェイスは29の言語に対応し、Macの言語に従います。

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
