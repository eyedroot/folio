<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ikona Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Poznámky, tabulky a webové stránky v jedné složce obyčejných souborů.<br>Nativní aplikace pro macOS, která staví na prvním místě Markdown.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · Čeština · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Poznámka ve Folio s obrázkem, zvýrazněným blokem a odškrtávacím seznamem](../../Docs/Images/notes.png)

Folio otevírá složku ve vašem Macu jako trezor. Poznámky jsou soubory Markdown, tabulky jsou soubory Excel a stránky jsou soubory HTML, takže je stále dokáže přečíst každá jiná aplikace. Stávající trezor Obsidian nebo složka na iCloud Drive fungují tak, jak jsou.

## Hlavní funkce

| | |
| --- | --- |
| **Poznámky Markdown** | Upravujte vizuálně nebo ve zdroji. Oba způsoby čtou a zapisují stejný soubor `.md`. |
| **Tabulky Excel** | Vytvářejte a upravujte skutečné sešity `.xlsx` se vzorci a formátováním. |
| **Stránky HTML** | Otevírejte soubory `.html` jako plnohodnotné stránky vedle svých poznámek. |
| **Artefakty Claude** | Ukládejte artefakty do trezoru. Folio je rozpozná a označí odznakem `claude`. |
| **Server MCP** | Nechte Claude Code, Codex, Cursor a další agenty pracovat s vašimi poznámkami prostřednictvím 24 nástrojů. |
| **Rychlá a nenáročná** | Asi 90 MiB paměti při nečinnosti, měřeno na sestavení Release. |

## Artefakty Claude a stránky HTML

![Artefakt HTML otevřený jako celá stránka, s odznakem claude v seznamu poznámek](../../Docs/Images/artifact.png)

Požádejte Claude, aby uložil artefakt do Folio, a stane se z něj soubor `.html` ve vašem trezoru. Folio přečte metadata v souboru, v seznamu poznámek zobrazí oranžový odznak `claude` a artefakt otevře jako celou stránku. Z poznámky na něj můžete odkázat pomocí `[[Sales Dashboard.html]]`.

Skripty a přístup k síti jsou vypnuté, dokud je pro daný soubor nepovolíte. Starší artefakt, který si zkopírujete sami, nemusí mít metadata, a tedy ani odznak.

## Tabulky Excel

![Sešit s rozpočtem a vzorci](../../Docs/Images/spreadsheet.png)

Stisknutím `⇧⌘N` vytvoříte sešit. Je to skutečný soubor Excel, který lze otevřít i v Numbers. Folio počítá běžné vzorce, například `SUM`, `AVERAGE` a `IF`. Pokud sešit obsahuje části, které nelze bezpečně upravit, Folio zachová originál.

## Agenti a MCP

![Připojení agentů v Nastavení](../../Docs/Images/mcp.png)

Folio obsahuje server MCP a nástroj pro příkazový řádek. V Nastavení připojte Claude Code, Codex, Cursor, Antigravity, Grok nebo OpenCode a zvolte složku a to, zda smí agent zapisovat.

- Prohledávejte poznámky, čtěte jednotlivé oddíly, procházejte odkazy a vypisujte značky nebo úkoly.
- Měňte oddíl, odškrtávací seznam nebo buňky tabulky. Změny stávajícího textu si lze nejprve prohlédnout.
- Ukládejte artefakty a vytvářejte poznámky a sešity.
- Text před každou změnou poznámky zůstává v historii verzí.

Přečtěte si [příručku k agentům](../../Docs/Agents.md) (korejsky).

## Psaní a hledání

![Vizuální úpravy s diagramem Mermaid v tmavém vzhledu](../../Docs/Images/dark.png)

- Markdown se projevuje už během psaní a `/` otevře nabídku bloků.
- Zvýrazněné bloky, tabulky, bloky kódu a diagramy Mermaid se zobrazují přímo v poznámce.
- `⌘P` najde poznámky, `⌘L` najde složky a `⇧⌘F` prohledá text trezoru.
- `#tags` seskupují poznámky. Značku najdete, když v `⌘P` začnete znakem `#`.
- `⌘H` porovná a obnoví dřívější verze.

![Hledání značky](../../Docs/Images/tags.png)

## Vaše soubory zůstávají vaše

- Folio před uložením soubor znovu zkontroluje a nepřepíše změnu provedenou jinou aplikací.
- Poznámky, vyhledávací index i historie zůstávají ve vašem Macu. Folio nemá žádné účty ani cloudovou službu.
- Rozhraní je k dispozici ve 29 jazycích a řídí se jazykem vašeho Macu.

## Stažení

[**Stáhnout Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Rozbalte soubor a přesuňte Folio do složky Aplikace. Potřebujete macOS 15 nebo novější a Mac s čipem Apple. Aplikace je notářsky ověřená společností Apple a upozorní vás na novou verzi.

## Sestavení

Potřebujete macOS 15 nebo novější, Swift 6.2 nebo novější a Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` vytvoří `dist/release/Folio.app`.

## Další informace

- [Příručka](../../Docs/Guide.md) (anglicky): všechny funkce, zkratky a omezení
- [Přispívání](../../AGENTS.md) (anglicky): pravidla pro bezpečnost souborů a paměť a postup testování
- [Záznam testů](../../Docs/Verification.md) (korejsky)
