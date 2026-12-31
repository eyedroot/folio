<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ikona Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Pište poznámky Markdown a upravujte sešity Excel (<code>.xlsx</code>) v jedné nativní aplikaci pro macOS.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Stáhnout Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.14">v0.1.14</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · Čeština · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Poznámka ve Folio s obrázkem, zvýrazněným blokem a odškrtávacím seznamem](../../Docs/Images/notes.png)

Otevřete složku na Macu jako úložiště Folio. Soubory zůstanou na svém místě, včetně poznámek v úložišti Obsidian nebo na iCloud Drivu.

## Sešity Excel (`.xlsx`)

V nabídce s ikonou tužky vyberte poznámku Markdown nebo sešit Excel. Stisknutím `⇧⌘N` vytvořte sešit nebo otevřete soubor `.xlsx` ze stejného seznamu jako poznámky. V tomto čtvrtletním rozpočtu buňka `E8` sčítá šest kategorií pomocí `=SUM(E2:E7)`. Po změně výdaje se aktualizují součet i procenta.

![Q4 Budget.xlsx ve Foliu se vzorcem pro E8 a vypočteným součtem](../../Docs/Images/spreadsheet.png)

[Stáhnout ukázkový sešit (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.14/Q4-Budget.xlsx)

V sešitech vytvořených ve Foliu můžete přidávat listy, měnit šířku sloupců, formátovat buňky a počítat vzorce jako `SUM`, `AVERAGE` a `IF`. Soubory lze otevřít také v Excelu a Numbers. Označte oblast a stisknutím `⌘1` ji naformátujte. Graf vytvoříte příkazem Vložit → Graf.

U sešitů uložených jinými aplikacemi Folio zachovává původní formátování v souboru a umožňuje upravovat pouze hodnoty buněk. Nebezpečné uložení blokuje, například při změnách sešitů se sdílenými nebo maticovými vzorci.

## Podporované soubory

| Formát | Přípony | Ve Foliu |
| --- | --- | --- |
| Markdown | `.md` | Čtěte a upravujte poznámky vizuálně nebo jako zdroj Markdown. |
| Excel | `.xlsx` | Vytvářejte a upravujte sešity se vzorci a formátováním. |
| HTML | `.html`, `.htm` | Prohlížejte stránky. Skripty a přístup k síti jsou ve výchozím stavu vypnuté. |
| PDF | `.pdf` | Čtěte, hledejte, přibližujte a sledujte odkazy na stránky jako `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Čtěte se zvýrazněním syntaxe a čísly řádků. Přepínejte mezi zdrojovým a odsazeným zobrazením. |
| CSV | `.csv` | Prohlížejte řádky a sloupce. Vzorce zůstávají textem. |
| Excel 97–2003 | `.xls` | Prohlédněte si náhled sešitu pomocí Rychlého náhledu macOS. |

Poznámky Markdown se otevírají ve Folio. V [**Nastavení → Otevírání souborů**](../../Docs/Images/file-opening.png) zvolte Folio nebo výchozí aplikaci Macu pro dalších 6 typů souborů (HTML zahrnuje .html i .htm). Upravovat lze pouze Markdown a XLSX. Kliknutím pravým tlačítkem na soubor můžete jednorázově použít druhou aplikaci.

## Hlavní funkce

| | |
| --- | --- |
| **Více úložišť** | Mějte pracovní i osobní složky otevřené současně a přepínejte mezi nimi v bočním panelu. |
| **Tabulky v poznámkách** | Přetažením změňte pořadí řádků a sloupců. Slučujte buňky, zarovnávejte text a upravujte výplně, barvy ohraničení a šířky čar. |
| **Artefakty Claude** | Ukládejte artefakty do trezoru. Folio je rozpozná a označí odznakem `claude`. |
| **Server MCP** | Nechte Claude Code, Codex, Cursor a další agenty pracovat s vašimi poznámkami prostřednictvím 25 nástrojů. |
| [**Hledání podle typu souboru**](../../Docs/Images/file-types.png) | Stiskněte `⌘P` a napište `.`, abyste viděli všechny podporované přípony. Zadáním `.xlsx` najdete sešity. |

## Artefakty Claude a stránky HTML

![Artefakt HTML otevřený jako celá stránka, s odznakem claude v seznamu poznámek](../../Docs/Images/artifact.png)

Požádejte Claude, aby uložil artefakt do Folio, a stane se z něj soubor `.html` ve vašem trezoru. Folio přečte metadata v souboru, v seznamu poznámek zobrazí oranžový odznak `claude` a artefakt otevře jako celou stránku. Z poznámky na něj můžete odkázat pomocí `[[Sales Dashboard.html]]`.

Skripty a přístup k síti jsou vypnuté, dokud je pro daný soubor nepovolíte. Starší artefakt, který si zkopírujete sami, nemusí mít metadata, a tedy ani odznak.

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
- `⇧⌘H` porovná a obnoví dřívější verze.

![Hledání značky](../../Docs/Images/tags.png)

## Vaše soubory zůstávají vaše

- Folio před uložením soubor znovu zkontroluje a nepřepíše změnu provedenou jinou aplikací.
- Poznámky, vyhledávací index i historie zůstávají ve vašem Macu. Folio nemá žádné účty ani cloudovou službu.
- Rozhraní je k dispozici ve 29 jazycích a řídí se jazykem vašeho Macu.

## Plány do budoucna

Zvažujeme následující možnosti. Termíny vydání zatím nejsou stanoveny.

- **AI agenti přímo ve Foliu.** Požádejte agenta, aby vyhledal související poznámky nebo navrhl úpravy.
- **Mobilní aplikace.** Čtěte a upravujte poznámky na telefonu.
- **Podpora Windows.** Otevřete úložiště a upravujte poznámky ve Foliu pro Windows.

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
