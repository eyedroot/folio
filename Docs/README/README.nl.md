<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio-symbool"></p>
<h1 align="center">Folio</h1>
<p align="center">Notities, spreadsheets en webpagina’s in één map met gewone bestanden.<br>Een native app voor macOS waarin Markdown vooropstaat.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · Nederlands · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Een notitie in Folio met een afbeelding, een callout en een checklist](../../Docs/Images/notes.png)

Folio opent een map op je Mac als kluis. Notities zijn Markdown-bestanden, spreadsheets zijn Excel-bestanden en pagina’s zijn HTML-bestanden, zodat elke andere app ze nog steeds kan lezen. Een bestaande Obsidian-kluis of een map in iCloud Drive werkt zoals hij is.

## Hoogtepunten

| | |
| --- | --- |
| **Markdown-notities** | Bewerk visueel of in de broncode. Beide lezen en schrijven hetzelfde `.md`-bestand. |
| **Excel-spreadsheets** | Maak en bewerk echte `.xlsx`-werkmappen met formules en opmaak. |
| **HTML-pagina’s** | Open `.html`-bestanden als volledige pagina’s naast je notities. |
| **Claude-artefacten** | Bewaar artefacten in de kluis. Folio herkent ze en markeert ze met een `claude`-badge. |
| **MCP-server** | Laat Claude Code, Codex, Cursor en andere agents via 24 tools met je notities werken. |
| **Snel en licht** | Ongeveer 90 MiB geheugen in rust, gemeten met een release-build. |

## Claude-artefacten en HTML-pagina’s

![Een HTML-artefact, geopend als volledige pagina, met een claude-badge in de notitielijst](../../Docs/Images/artifact.png)

Vraag Claude om een artefact in Folio te bewaren en het wordt een `.html`-bestand in je kluis. Folio leest de metadata in het bestand, toont een oranje `claude`-badge in de notitielijst en opent het artefact als volledige pagina. Je kunt er vanuit een notitie naar linken met `[[Sales Dashboard.html]]`.

Scripts en netwerktoegang staan uit totdat je ze voor een bestand toestaat. Een ouder artefact dat je er zelf in kopieert, heeft mogelijk geen metadata en dus geen badge.

## Excel-spreadsheets

![Een budgetwerkmap met formules](../../Docs/Images/spreadsheet.png)

Druk op `⇧⌘N` om een werkmap aan te maken. Het is een echt Excel-bestand dat ook in Numbers opent. Folio berekent veelgebruikte formules zoals `SUM`, `AVERAGE` en `IF`. Als een werkmap onderdelen bevat die niet veilig bewerkt kunnen worden, behoudt Folio het origineel.

## Agents en MCP

![Agentverbindingen in Instellingen](../../Docs/Images/mcp.png)

Folio bevat een MCP-server en een commandoregeltool. Verbind Claude Code, Codex, Cursor, Antigravity, Grok of OpenCode in Instellingen en kies de map en of de agent mag schrijven.

- Doorzoek notities, lees één sectie, volg koppelingen en toon lijsten van tags of taken.
- Wijzig een sectie, een checklist of cellen in een spreadsheet. Wijzigingen in bestaande tekst kun je eerst als voorvertoning bekijken.
- Bewaar artefacten en maak notities en werkmappen aan.
- De tekst van vóór elke wijziging in een notitie blijft in de versiegeschiedenis.

Zie de [handleiding voor agents](../../Docs/Agents.md) (Koreaans).

## Schrijven en zoeken

![Visueel bewerken met een Mermaid-diagram in de donkere weergave](../../Docs/Images/dark.png)

- Markdown wordt toegepast terwijl je typt en `/` opent een menu met blokken.
- Callouts, tabellen, codeblokken en Mermaid-diagrammen verschijnen in de notitie.
- `⌘P` zoekt notities, `⌘L` zoekt mappen en `⇧⌘F` doorzoekt de tekst van de kluis.
- `#tags` groeperen notities. Begin in `⌘P` met `#` om een tag te zoeken.
- `⌘H` vergelijkt eerdere versies en zet ze terug.

![Een tag zoeken](../../Docs/Images/tags.png)

## Je bestanden blijven van jou

- Folio controleert een bestand opnieuw voordat het wordt bewaard en overschrijft geen wijziging van een andere app.
- Notities, zoekindex en geschiedenis blijven op je Mac. Folio heeft geen accounts en geen clouddienst.
- De interface is beschikbaar in 29 talen en volgt de taal van je Mac.

## Download

[**Download Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Pak het bestand uit en verplaats Folio naar de map Apps. Je hebt macOS 15 of nieuwer en een Mac met Apple chip nodig. De app is door Apple genotariseerd en laat het weten als er een nieuwe versie is.

## Bouwen

Je hebt macOS 15 of nieuwer, Swift 6.2 of nieuwer en Xcode nodig.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` maakt `dist/release/Folio.app`.

## Meer

- [Handleiding](../../Docs/Guide.md) (Engels): alle functies, toetscombinaties en beperkingen
- [Bijdragen](../../AGENTS.md) (Engels): regels voor bestandsveiligheid en geheugen, en hoe je test
- [Testverslag](../../Docs/Verification.md) (Koreaans)
