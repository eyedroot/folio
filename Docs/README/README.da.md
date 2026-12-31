<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio-symbol"></p>
<h1 align="center">Folio</h1>
<p align="center">Skriv Markdown-noter og rediger Excel-projektmapper (<code>.xlsx</code>) i én indbygget macOS-app.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Download Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.14">v0.1.14</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · Dansk · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![En note i Folio med et billede, en callout og en tjekliste](../../Docs/Images/notes.png)

Åbn en mappe på din Mac som en Folio-vault. Dine filer bliver, hvor de er, også noter i en Obsidian-vault eller i iCloud Drive.

## Excel-projektmapper (`.xlsx`)

Vælg en Markdown-note eller en Excel-projektmappe i menuen med blyanten. Tryk på `⇧⌘N` for at oprette en projektmappe, eller åbn en `.xlsx`-fil fra samme liste som dine noter. I dette kvartalsbudget summerer celle `E8` seks kategorier med `=SUM(E2:E7)`. Når du ændrer en udgift, opdateres summen og procenterne.

![Q4 Budget.xlsx i Folio med formlen for E8 og den beregnede sum](../../Docs/Images/spreadsheet.png)

[Hent eksempelprojektmappen (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.14/Q4-Budget.xlsx)

I projektmapper oprettet i Folio kan du tilføje ark, ændre kolonnebredder, formatere celler og beregne formler som `SUM`, `AVERAGE` og `IF`. Filerne kan også åbnes i Excel og Numbers. Markér et område, og tryk på `⌘1` for at formatere det, eller vælg Indsæt → Diagram for at vise dataene i et diagram.

For projektmapper gemt af andre apps bevarer Folio den oprindelige formatering i filen og begrænser redigering til celleværdier. Folio blokerer usikker arkivering, herunder ændringer i projektmapper med delte formler eller matrixformler.

## Understøttede filer

| Format | Filendelser | I Folio |
| --- | --- | --- |
| Markdown | `.md` | Læs og rediger noter visuelt eller som Markdown-kilde. |
| Excel | `.xlsx` | Opret og rediger projektmapper med formler og formatering. |
| HTML | `.html`, `.htm` | Vis sider. Scripts og netværksadgang er slået fra som standard. |
| PDF | `.pdf` | Læs, søg, zoom og følg links til en side som `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Læs med syntaksfremhævning og linjenumre. Skift mellem kildevisning og indrykket visning. |
| CSV | `.csv` | Vis rækker og kolonner. Formler forbliver tekst. |
| Excel 97–2003 | `.xls` | Se en forhåndsvisning af projektmappen med macOS Quick Look. |

Markdown-noter åbnes i Folio. I [**Indstillinger → Åbning af arkiver**](../../Docs/Images/file-opening.png) kan du vælge Folio eller Mac’ens standardapp for de øvrige 6 filtyper (HTML omfatter .html og .htm). Kun Markdown og XLSX kan redigeres. Højreklik på en fil for at bruge den anden app én gang.

## Højdepunkter

| | |
| --- | --- |
| **Flere vaults** | Hold arbejdsmapper og personlige mapper åbne samtidig, og skift mellem dem i indholdsoversigten. |
| **Tabeller i noter** | Træk for at ændre rækkefølgen af rækker og kolonner. Flet celler, juster tekst og tilpas udfyldning, kantfarver og linjebredder. |
| **Claude-artefakter** | Gem artefakter i boksen. Folio genkender dem og markerer dem med et `claude`-mærke. |
| **MCP-server** | Lad Claude Code, Codex, Cursor og andre agenter arbejde med dine noter via 25 værktøjer. |
| [**Søg efter filtype**](../../Docs/Images/file-types.png) | Tryk på `⌘P`, og skriv `.` for at se alle understøttede filendelser. Skriv `.xlsx` for at finde projektmapper. |

## Claude-artefakter og HTML-sider

![Et HTML-artefakt åbnet som en hel side, med et claude-mærke på notelisten](../../Docs/Images/artifact.png)

Bed Claude om at gemme et artefakt i Folio, og det bliver til en `.html`-fil i din boks. Folio læser metadataene i filen, viser et orange `claude`-mærke på notelisten og åbner artefaktet som en hel side. Du kan linke til det fra en note med `[[Sales Dashboard.html]]`.

Scripts og netværksadgang er slået fra, indtil du tillader dem for en fil. Et ældre artefakt, som du selv kopierer ind, har måske ingen metadata og derfor intet mærke.

## Agenter og MCP

![Agentforbindelser i Indstillinger](../../Docs/Images/mcp.png)

Folio indeholder en MCP-server og et kommandolinjeværktøj. Forbind Claude Code, Codex, Cursor, Antigravity, Grok eller OpenCode i Indstillinger, og vælg mappen, og om agenten må skrive.

- Søg i noter, læs en enkelt sektion, følg links, og få vist lister over tags eller opgaver.
- Skift en sektion, en tjekliste eller celler i et regneark. Ændringer af eksisterende tekst kan først ses i et eksempel.
- Gem artefakter, og opret noter og projektmapper.
- Teksten fra før hver ændring af en note bliver i versionshistorikken.

Se [agentvejledningen](../../Docs/Agents.md) (på koreansk).

## Skrivning og søgning

![Visuel redigering med et Mermaid-diagram i mørk fremtoning](../../Docs/Images/dark.png)

- Markdown slår igennem, mens du skriver, og `/` åbner en menu med blokke.
- Callouts, tabeller, kodeblokke og Mermaid-diagrammer vises i noten.
- `⌘P` finder noter, `⌘L` finder mapper, og `⇧⌘F` søger i teksten i boksen.
- `#tags` grupperer noter. Start med `#` i `⌘P` for at finde et tag.
- `⇧⌘H` sammenligner og gendanner tidligere versioner.

![Søgning efter et tag](../../Docs/Images/tags.png)

## Dine filer forbliver dine

- Folio kontrollerer en fil igen, før den gemmes, og overskriver ikke en ændring fra en anden app.
- Noter, søgeindeks og historik bliver på din Mac. Folio har ingen konti og ingen skytjeneste.
- Brugerfladen findes på 29 sprog og følger sproget på din Mac.

## Planer for Folio

Vi overvejer følgende idéer. Der er endnu ikke fastsat nogen udgivelsesdatoer.

- **AI-agenter i Folio.** Bed en agent om at finde relaterede noter eller foreslå ændringer direkte i Folio.
- **Mobilapp.** Læs og rediger dine noter på telefonen.
- **Understøttelse af Windows.** Åbn din vault, og rediger noter i Folio til Windows.

## Download

[**Hent Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Pak filen ud, og flyt Folio til mappen Apps. Du skal bruge macOS 15 eller nyere og en Mac med Apple-chip. Appen er notariseret af Apple og giver besked, når der er en ny version.

## Byg selv

Du skal bruge macOS 15 eller nyere, Swift 6.2 eller nyere og Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` opretter `dist/release/Folio.app`.

## Mere

- [Vejledning](../../Docs/Guide.md) (på engelsk): alle funktioner, genveje og begrænsninger
- [Bidrag](../../AGENTS.md) (på engelsk): regler for filsikkerhed og hukommelse, og hvordan man tester
- [Testlog](../../Docs/Verification.md) (på koreansk)
