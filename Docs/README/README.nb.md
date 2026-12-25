<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio-symbol"></p>
<h1 align="center">Folio</h1>
<p align="center">Notater, regneark og nettsider i én mappe med vanlige filer.<br>En innebygd app for macOS med Markdown i første rekke.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · Norsk bokmål · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Et notat i Folio med et bilde, en infoboks og en sjekkliste](../../Docs/Images/notes.png)

Folio åpner en mappe på Mac-en din som et hvelv. Notater er Markdown-filer, regneark er Excel-filer og sider er HTML-filer, slik at alle andre apper fortsatt kan lese dem. Et eksisterende Obsidian-hvelv eller en mappe i iCloud Drive virker som den er.

## Høydepunkter

| | |
| --- | --- |
| **Markdown-notater** | Rediger visuelt eller i kilden. Begge leser og skriver den samme `.md`-filen. |
| **Excel-regneark** | Opprett og rediger ekte `.xlsx`-arbeidsbøker med formler og formater. |
| **HTML-sider** | Åpne `.html`-filer som hele sider ved siden av notatene dine. |
| **Claude-artefakter** | Lagre artefakter i hvelvet. Folio gjenkjenner dem og markerer dem med et `claude`-merke. |
| **MCP-server** | La Claude Code, Codex, Cursor og andre agenter arbeide med notatene dine gjennom 24 verktøy. |
| **Rask og lett** | Omtrent 90 MiB minne i hvile, målt med et release-bygg. |

## Claude-artefakter og HTML-sider

![En HTML-artefakt åpnet som en hel side, med et claude-merke i notatlisten](../../Docs/Images/artifact.png)

Be Claude om å lagre en artefakt i Folio, så blir den en `.html`-fil i hvelvet ditt. Folio leser metadataene i filen, viser et oransje `claude`-merke i notatlisten og åpner artefakten som en hel side. Du kan lenke til den fra et notat med `[[Sales Dashboard.html]]`.

Skript og nettverkstilgang er slått av til du tillater dem for en fil. En eldre artefakt som du selv kopierer inn, har kanskje ingen metadata og derfor intet merke.

## Excel-regneark

![En budsjettarbeidsbok med formler](../../Docs/Images/spreadsheet.png)

Trykk på `⇧⌘N` for å opprette en arbeidsbok. Det er en ekte Excel-fil som også kan åpnes i Numbers. Folio beregner vanlige formler som `SUM`, `AVERAGE` og `IF`. Hvis en arbeidsbok har deler som ikke kan redigeres trygt, beholder Folio originalen.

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
- `⌘H` sammenligner og gjenoppretter tidligere versjoner.

![Finne en emneknagg](../../Docs/Images/tags.png)

## Filene dine forblir dine

- Folio kontrollerer en fil på nytt før den lagres, og overskriver ikke en endring fra en annen app.
- Notater, søkeindeks og historikk blir på Mac-en din. Folio har ingen kontoer og ingen skytjeneste.
- Grensesnittet finnes på 29 språk og følger språket på Mac-en din.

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
