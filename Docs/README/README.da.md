<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio-symbol"></p>
<h1 align="center">Folio</h1>
<p align="center">Noter, regneark og websider i én mappe med almindelige filer.<br>En indbygget app til macOS med Markdown i første række.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · Dansk · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![En note i Folio med et billede, en callout og en tjekliste](../../Docs/Images/notes.png)

Folio åbner en mappe på din Mac som en boks. Noter er Markdown-filer, regneark er Excel-filer, og sider er HTML-filer, så alle andre apps stadig kan læse dem. En eksisterende Obsidian-boks eller en mappe i iCloud Drive virker, som den er.

## Højdepunkter

| | |
| --- | --- |
| **Markdown-noter** | Rediger visuelt eller i kilden. Begge læser og skriver den samme `.md`-fil. |
| **Excel-regneark** | Opret og rediger ægte `.xlsx`-projektmapper med formler og formater. |
| **HTML-sider** | Åbn `.html`-filer som hele sider ved siden af dine noter. |
| **Claude-artefakter** | Gem artefakter i boksen. Folio genkender dem og markerer dem med et `claude`-mærke. |
| **MCP-server** | Lad Claude Code, Codex, Cursor og andre agenter arbejde med dine noter via 24 værktøjer. |
| **Hurtig og let** | Omkring 90 MiB hukommelse i hvile, målt med et release-build. |

## Claude-artefakter og HTML-sider

![Et HTML-artefakt åbnet som en hel side, med et claude-mærke på notelisten](../../Docs/Images/artifact.png)

Bed Claude om at gemme et artefakt i Folio, og det bliver til en `.html`-fil i din boks. Folio læser metadataene i filen, viser et orange `claude`-mærke på notelisten og åbner artefaktet som en hel side. Du kan linke til det fra en note med `[[Sales Dashboard.html]]`.

Scripts og netværksadgang er slået fra, indtil du tillader dem for en fil. Et ældre artefakt, som du selv kopierer ind, har måske ingen metadata og derfor intet mærke.

## Excel-regneark

![En budgetprojektmappe med formler](../../Docs/Images/spreadsheet.png)

Tryk på `⇧⌘N` for at oprette en projektmappe. Det er en ægte Excel-fil, som også kan åbnes i Numbers. Folio beregner almindelige formler såsom `SUM`, `AVERAGE` og `IF`. Hvis en projektmappe har dele, der ikke kan redigeres sikkert, bevarer Folio originalen.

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
- `⌘H` sammenligner og gendanner tidligere versioner.

![Søgning efter et tag](../../Docs/Images/tags.png)

## Dine filer forbliver dine

- Folio kontrollerer en fil igen, før den gemmes, og overskriver ikke en ændring fra en anden app.
- Noter, søgeindeks og historik bliver på din Mac. Folio har ingen konti og ingen skytjeneste.
- Brugerfladen findes på 29 sprog og følger sproget på din Mac.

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
