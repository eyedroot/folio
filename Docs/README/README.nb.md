<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio-symbol"></p>
<h1 align="center">Folio</h1>
<p align="center">Skriv Markdown-notater og rediger Excel-arbeidsbøker (<code>.xlsx</code>) i én innebygd macOS-app.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Last ned Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.12">v0.1.12</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · Norsk bokmål · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Et notat i Folio med et bilde, en infoboks og en sjekkliste](../../Docs/Images/notes.png)

Åpne en mappe på Macen som et Folio-hvelv. Filene blir der de er, også notater i et Obsidian-hvelv eller i iCloud Drive.

## Excel-arbeidsbøker (`.xlsx`)

Velg et Markdown-notat eller en Excel-arbeidsbok i blyantmenyen. Trykk `⇧⌘N` for å opprette en arbeidsbok, eller åpne en `.xlsx`-fil fra samme liste som notatene dine. I dette kvartalsbudsjettet summerer celle `E8` seks kategorier med `=SUM(E2:E7)`. Når du endrer en utgift, oppdateres summen og prosentandelene.

![Q4 Budget.xlsx i Folio med formelen for E8 og den beregnede summen](../../Docs/Images/spreadsheet.png)

[Last ned eksempelarbeidsboken (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.12/Q4-Budget.xlsx)

I arbeidsbøker du oppretter i Folio, kan du legge til ark, endre kolonnebredder, formatere celler og beregne formler som `SUM`, `AVERAGE` og `IF`. Filene kan også åpnes i Excel og Numbers. Merk et område og trykk på `⌘1` for å formatere det, eller velg Sett inn → Diagram for å lage et diagram.

For arbeidsbøker lagret av andre apper bevarer Folio den opprinnelige formateringen i filen og begrenser redigering til celleverdier. Folio blokkerer utrygg lagring, blant annet endringer i arbeidsbøker med delte formler eller matriseformler.

## Støttede filer

| Format | Filendelser | I Folio |
| --- | --- | --- |
| Markdown | `.md` | Les og rediger notater visuelt eller som Markdown-kilde. |
| Excel | `.xlsx` | Opprett og rediger arbeidsbøker med formler og formatering. |
| HTML | `.html`, `.htm` | Vis sider. Skript og nettverkstilgang er slått av som standard. |
| PDF | `.pdf` | Les, søk, zoom og følg lenker til en side som `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Les med syntaksmarkering og linjenumre. Bytt mellom kildevisning og innrykket visning. |
| CSV | `.csv` | Vis rader og kolonner. Formler forblir tekst. |
| Excel 97–2003 | `.xls` | Forhåndsvis arbeidsboken med macOS Quick Look. |

Markdown-notater åpnes i Folio. I [**Innstillinger → Åpning av filer**](../../Docs/Images/file-opening.png) velger du Folio eller Macens standardapp for de andre 6 filtypene (HTML omfatter .html og .htm). Bare Markdown og XLSX kan redigeres. Høyreklikk på en fil for å bruke den andre appen én gang.

## Høydepunkter

| | |
| --- | --- |
| **Flere hvelv** | Hold jobbmapper og personlige mapper åpne samtidig og bytt mellom dem i sidepanelet. |
| **Tabeller i notater** | Dra rader og kolonner for å endre rekkefølgen. Slå sammen celler, juster tekst og tilpass fyll, kantfarger og linjebredder. |
| **Claude-artefakter** | Lagre artefakter i hvelvet. Folio gjenkjenner dem og markerer dem med et `claude`-merke. |
| **MCP-server** | La Claude Code, Codex, Cursor og andre agenter arbeide med notatene dine gjennom 25 verktøy. |
| [**Søk etter filtype**](../../Docs/Images/file-types.png) | Trykk `⌘P` og skriv `.` for å se alle støttede filendelser. Skriv `.xlsx` for å finne arbeidsbøker. |

## Claude-artefakter og HTML-sider

![En HTML-artefakt åpnet som en hel side, med et claude-merke i notatlisten](../../Docs/Images/artifact.png)

Be Claude om å lagre en artefakt i Folio, så blir den en `.html`-fil i hvelvet ditt. Folio leser metadataene i filen, viser et oransje `claude`-merke i notatlisten og åpner artefakten som en hel side. Du kan lenke til den fra et notat med `[[Sales Dashboard.html]]`.

Skript og nettverkstilgang er slått av til du tillater dem for en fil. En eldre artefakt som du selv kopierer inn, har kanskje ingen metadata og derfor intet merke.

## Agenter og MCP

![Agenttilkoblinger i Innstillinger](../../Docs/Images/mcp.png)

Folio har en MCP-server og et kommandolinjeverktøy. Koble til Claude Code, Codex, Cursor, Antigravity, Grok eller OpenCode i Innstillinger, og velg mappen og om agenten får skrive.

- Søk i notater, les én enkelt seksjon, følg lenker og vis lister over emneknagger eller oppgaver.
- Endre en seksjon, en sjekkliste eller celler i et regneark. Endringer i eksisterende tekst kan forhåndsvises først.
- Lagre artefakter og opprett notater og arbeidsbøker.
- Teksten fra før hver endring i et notat blir liggende i versjonshistorikken.

Se [agentveiledningen](../../Docs/Agents.md) (på koreansk).

## Skriving og søking

![Visuell redigering med et Mermaid-diagram i mørkt utseende](../../Docs/Images/dark.png)

- Markdown trer i kraft mens du skriver, og `/` åpner en meny med blokker.
- Infobokser, tabeller, kodeblokker og Mermaid-diagrammer vises i notatet.
- `⌘P` finner notater, `⌘L` finner mapper og `⇧⌘F` søker i teksten i hvelvet.
- `#tags` grupperer notater. Start med `#` i `⌘P` for å finne en emneknagg.
- `⇧⌘H` sammenligner og gjenoppretter tidligere versjoner.

![Finne en emneknagg](../../Docs/Images/tags.png)

## Filene dine forblir dine

- Folio kontrollerer en fil på nytt før den lagres, og overskriver ikke en endring fra en annen app.
- Notater, søkeindeks og historikk blir på Mac-en din. Folio har ingen kontoer og ingen skytjeneste.
- Grensesnittet finnes på 29 språk og følger språket på Mac-en din.

## Planer for Folio

Vi vurderer følgende ideer. Ingen lanseringsdatoer er fastsatt ennå.

- **KI-agenter i Folio.** Be en agent finne relaterte notater eller foreslå endringer direkte i Folio.
- **Mobilapp.** Les og rediger notatene dine på telefonen.
- **Støtte for Windows.** Åpne hvelvet ditt og rediger notater i Folio for Windows.

## Nedlasting

[**Last ned Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Pakk ut filen og flytt Folio til Programmer-mappen. Du trenger macOS 15 eller nyere og en Mac med Apple-chip. Appen er notarisert av Apple og sier fra når det finnes en ny versjon.

## Bygging

Du trenger macOS 15 eller nyere, Swift 6.2 eller nyere og Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` oppretter `dist/release/Folio.app`.

## Mer

- [Veiledning](../../Docs/Guide.md) (på engelsk): alle funksjoner, snarveier og begrensninger
- [Bidra](../../AGENTS.md) (på engelsk): regler for filsikkerhet og minne, og hvordan man tester
- [Testlogg](../../Docs/Verification.md) (på koreansk)
