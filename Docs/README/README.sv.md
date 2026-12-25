<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folios symbol"></p>
<h1 align="center">Folio</h1>
<p align="center">Anteckningar, kalkylark och webbsidor i en mapp med vanliga filer.<br>En inbyggd app för macOS med Markdown i första hand.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · Svenska · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![En anteckning i Folio med en bild, en faktaruta och en checklista](../../Docs/Images/notes.png)

Folio öppnar en mapp på din Mac som ett valv. Anteckningar är Markdown-filer, kalkylark är Excel-filer och sidor är HTML-filer, så alla andra appar kan fortfarande läsa dem. Ett befintligt Obsidian-valv eller en mapp i iCloud Drive fungerar som den är.

## Höjdpunkter

| | |
| --- | --- |
| **Markdown-anteckningar** | Redigera visuellt eller i källkoden. Båda läser och skriver samma `.md`-fil. |
| **Excel-kalkylark** | Skapa och redigera riktiga `.xlsx`-arbetsböcker med formler och format. |
| **HTML-sidor** | Öppna `.html`-filer som hela sidor bredvid dina anteckningar. |
| **Claude-artefakter** | Spara artefakter i valvet. Folio känner igen dem och märker dem med en `claude`-märkning. |
| **MCP-server** | Låt Claude Code, Codex, Cursor och andra agenter arbeta med dina anteckningar genom 24 verktyg. |
| **Snabb och lätt** | Cirka 90 MiB minne i viloläge, uppmätt med en release-version. |

## Claude-artefakter och HTML-sidor

![En HTML-artefakt öppen som hel sida, med en claude-märkning i anteckningslistan](../../Docs/Images/artifact.png)

Be Claude spara en artefakt i Folio så blir den en `.html`-fil i ditt valv. Folio läser metadata i filen, visar en orange `claude`-märkning i anteckningslistan och öppnar artefakten som en hel sida. Du kan länka till den från en anteckning med `[[Sales Dashboard.html]]`.

Skript och nätverksåtkomst är avstängda tills du tillåter dem för en fil. En äldre artefakt som du själv kopierar in kan sakna metadata och får därför ingen märkning.

## Excel-kalkylark

![En budgetarbetsbok med formler](../../Docs/Images/spreadsheet.png)

Tryck på `⇧⌘N` för att skapa en arbetsbok. Det är en riktig Excel-fil som även kan öppnas i Numbers. Folio beräknar vanliga formler som `SUM`, `AVERAGE` och `IF`. Om en arbetsbok har delar som inte kan redigeras säkert behåller Folio originalet.

## Agenter och MCP

![Agentanslutningar i Inställningar](../../Docs/Images/mcp.png)

Folio innehåller en MCP-server och ett kommandoradsverktyg. Anslut Claude Code, Codex, Cursor, Antigravity, Grok eller OpenCode i Inställningar och välj mappen och om agenten får skriva.

- Sök i anteckningar, läs ett enskilt avsnitt, följ länkar och lista taggar eller uppgifter.
- Ändra ett avsnitt, en checklista eller celler i ett kalkylark. Ändringar av befintlig text kan förhandsvisas först.
- Spara artefakter och skapa anteckningar och arbetsböcker.
- Texten före varje ändring i en anteckning finns kvar i versionshistoriken.

Se [agentguiden](../../Docs/Agents.md) (på koreanska).

## Skriva och hitta

![Visuell redigering med ett Mermaid-diagram i mörkt utseende](../../Docs/Images/dark.png)

- Markdown börjar gälla medan du skriver, och `/` öppnar en meny med block.
- Faktarutor, tabeller, kodblock och Mermaid-diagram visas i anteckningen.
- `⌘P` hittar anteckningar, `⌘L` hittar mappar och `⇧⌘F` söker i texten i valvet.
- `#tags` grupperar anteckningar. Börja med `#` i `⌘P` för att hitta en tagg.
- `⌘H` jämför och återställer tidigare versioner.

![Hitta en tagg](../../Docs/Images/tags.png)

## Dina filer förblir dina

- Folio kontrollerar en fil igen innan den sparas och skriver inte över en ändring från en annan app.
- Anteckningar, sökindex och historik stannar på din Mac. Folio har inga konton och ingen molntjänst.
- Gränssnittet finns på 29 språk och följer språket på din Mac.

## Hämta

[**Hämta Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Packa upp filen och flytta Folio till mappen Appar. Du behöver macOS 15 eller senare och en Mac med Apple-chip. Appen är notariserad av Apple och meddelar när det finns en ny version.

## Bygga

Du behöver macOS 15 eller senare, Swift 6.2 eller senare och Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` skapar `dist/release/Folio.app`.

## Mer

- [Handbok](../../Docs/Guide.md) (på engelska): alla funktioner, kortkommandon och begränsningar
- [Bidra](../../AGENTS.md) (på engelska): regler för filsäkerhet och minne, och hur man testar
- [Testprotokoll](../../Docs/Verification.md) (på koreanska)
