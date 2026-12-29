<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folios symbol"></p>
<h1 align="center">Folio</h1>
<p align="center">Skriv Markdown-anteckningar och redigera Excel-arbetsböcker (<code>.xlsx</code>) i en inbyggd macOS-app.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Hämta Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.10">v0.1.10</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · Svenska · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![En anteckning i Folio med en bild, en faktaruta och en checklista](../../Docs/Images/notes.png)

Öppna en mapp på din Mac som ett Folio-valv. Dina filer ligger kvar där de är, även anteckningar i ett Obsidian-valv eller i iCloud Drive.

## Excel-arbetsböcker (`.xlsx`)

Välj en Markdown-anteckning eller en Excel-arbetsbok i pennmenyn. Tryck på `⇧⌘N` för att skapa en arbetsbok eller öppna en `.xlsx`-fil från samma lista som anteckningarna. I den här kvartalsbudgeten summerar cell `E8` sex kategorier med `=SUM(E2:E7)`. Ändra en utgift så uppdateras summan och procentsatserna.

![Q4 Budget.xlsx i Folio med formeln för E8 och den beräknade summan](../../Docs/Images/spreadsheet.png)

[Hämta exempelarbetsboken (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.10/Q4-Budget.xlsx)

I arbetsböcker som skapats i Folio kan du lägga till blad, ändra kolumnbredd, formatera celler och beräkna formler som `SUM`, `AVERAGE` och `IF`. Filerna kan även öppnas i Excel och Numbers. Markera ett område och tryck på `⌘1` för att formatera det, eller välj Infoga → Diagram för att skapa ett diagram.

För arbetsböcker som sparats av andra appar bevarar Folio originalformateringen i filen och begränsar redigering till cellvärden. Osäker sparning blockeras, även ändringar i arbetsböcker med delade formler eller matrisformler.

## Filformat som stöds

| Format | Filtillägg | I Folio |
| --- | --- | --- |
| Markdown | `.md` | Läs och redigera anteckningar visuellt eller som Markdown-källa. |
| Excel | `.xlsx` | Skapa och redigera arbetsböcker med formler och formatering. |
| HTML | `.html`, `.htm` | Visa sidor. Skript och nätverksåtkomst är avstängda som standard. |
| PDF | `.pdf` | Läs, sök, zooma och följ länkar till en sida som `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Läs med syntaxmarkering och radnummer. Växla mellan källvy och indragen vy. |
| CSV | `.csv` | Visa rader och kolumner. Formler förblir text. |
| Excel 97–2003 | `.xls` | Förhandsvisa arbetsboken med macOS Quick Look. |

Markdown-anteckningar öppnas i Folio. I [**Inställningar → Öppna filer**](../../Docs/Images/file-opening.png) väljer du Folio eller Macens förvalda app för de andra 6 filtyperna (HTML omfattar .html och .htm). Bara Markdown och XLSX kan redigeras. Högerklicka på en fil för att använda den andra appen en gång.

## Höjdpunkter

| | |
| --- | --- |
| **Flera valv** | Ha arbetsmappar och privata mappar öppna samtidigt och växla mellan dem i sidofältet. |
| **Tabeller i anteckningar** | Dra för att ändra ordningen på rader och kolumner. Slå ihop celler, justera text och ändra fyllning, kantfärger och linjebredd. |
| **Claude-artefakter** | Spara artefakter i valvet. Folio känner igen dem och märker dem med en `claude`-märkning. |
| **MCP-server** | Låt Claude Code, Codex, Cursor och andra agenter arbeta med dina anteckningar genom 25 verktyg. |
| [**Sök efter filtyp**](../../Docs/Images/file-types.png) | Tryck på `⌘P` och skriv `.` för att se alla filändelser som stöds. Ange `.xlsx` för att hitta arbetsböcker. |

## Claude-artefakter och HTML-sidor

![En HTML-artefakt öppen som hel sida, med en claude-märkning i anteckningslistan](../../Docs/Images/artifact.png)

Be Claude spara en artefakt i Folio så blir den en `.html`-fil i ditt valv. Folio läser metadata i filen, visar en orange `claude`-märkning i anteckningslistan och öppnar artefakten som en hel sida. Du kan länka till den från en anteckning med `[[Sales Dashboard.html]]`.

Skript och nätverksåtkomst är avstängda tills du tillåter dem för en fil. En äldre artefakt som du själv kopierar in kan sakna metadata och får därför ingen märkning.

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
- `⇧⌘H` jämför och återställer tidigare versioner.

![Hitta en tagg](../../Docs/Images/tags.png)

## Dina filer förblir dina

- Folio kontrollerar en fil igen innan den sparas och skriver inte över en ändring från en annan app.
- Anteckningar, sökindex och historik stannar på din Mac. Folio har inga konton och ingen molntjänst.
- Gränssnittet finns på 29 språk och följer språket på din Mac.

## Framtidsplaner

Vi undersöker följande idéer. Inga utgivningsdatum har fastställts.

- **AI-agenter i appen.** Be en agent hitta relaterade anteckningar eller föreslå ändringar direkt i Folio.
- **Mobilapp.** Läs och redigera anteckningar på telefonen.
- **Stöd för Windows.** Öppna ditt valv och redigera anteckningar i Folio på Windows.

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
