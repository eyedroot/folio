<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio-symbool"></p>
<h1 align="center">Folio</h1>
<p align="center">Schrijf Markdown-notities en bewerk Excel-werkmappen (<code>.xlsx</code>) in één native macOS-app.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Download Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.11">v0.1.11</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · Nederlands · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Een notitie in Folio met een afbeelding, een callout en een checklist](../../Docs/Images/notes.png)

Open een map op je Mac als Folio-vault. Je bestanden blijven op hun plek, ook notities in een Obsidian-vault of iCloud Drive.

## Excel-werkmappen (`.xlsx`)

Kies in het potloodmenu een Markdown-notitie of een Excel-werkmap. Druk op `⇧⌘N` om een werkmap te maken of open een `.xlsx`-bestand vanuit dezelfde lijst als je notities. In dit kwartaalbudget telt cel `E8` zes categorieën op met `=SUM(E2:E7)`. Als je een uitgave wijzigt, worden het totaal en de percentages bijgewerkt.

![Q4 Budget.xlsx in Folio met de formule voor E8 en het berekende totaal](../../Docs/Images/spreadsheet.png)

[Voorbeeldwerkmap downloaden (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.11/Q4-Budget.xlsx)

In werkmappen die je in Folio maakt, kun je bladen toevoegen, kolombreedtes aanpassen, cellen opmaken en formules zoals `SUM`, `AVERAGE` en `IF` berekenen. De bestanden openen ook in Excel en Numbers. Selecteer een bereik en druk op `⌘1` om het op te maken of kies Voeg in → Grafiek om een grafiek te maken.

Bij werkmappen die door andere apps zijn opgeslagen, bewaart Folio de oorspronkelijke opmaak in het bestand en kun je alleen celwaarden wijzigen. Folio blokkeert onveilig opslaan, waaronder wijzigingen aan werkmappen met gedeelde formules of matrixformules.

## Ondersteunde bestanden

| Formaat | Extensies | In Folio |
| --- | --- | --- |
| Markdown | `.md` | Lees en bewerk notities visueel of als Markdown-bron. |
| Excel | `.xlsx` | Maak en bewerk werkmappen met formules en opmaak. |
| HTML | `.html`, `.htm` | Bekijk pagina’s. Scripts en netwerktoegang staan standaard uit. |
| PDF | `.pdf` | Lees, zoek, zoom en volg links naar een pagina zoals `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Lees met syntaxisaccentuering en regelnummers. Wissel tussen bronweergave en ingesprongen weergave. |
| CSV | `.csv` | Bekijk rijen en kolommen. Formules blijven tekst. |
| Excel 97–2003 | `.xls` | Bekijk een voorvertoning van de werkmap met macOS Quick Look. |

Markdown-notities worden geopend in Folio. Kies in [**Instellingen → Bestanden openen**](../../Docs/Images/file-opening.png) voor de andere 6 bestandstypen (HTML omvat .html en .htm) Folio of de standaardapp van de Mac. Alleen Markdown en XLSX kunnen worden bewerkt. Klik met de rechtermuisknop op een bestand om eenmalig de andere app te gebruiken.

## Hoogtepunten

| | |
| --- | --- |
| **Meerdere vaults** | Houd werk- en privémappen samen open en wissel ertussen in de navigatiekolom. |
| **Tabellen in notities** | Sleep rijen en kolommen om de volgorde te wijzigen. Voeg cellen samen, lijn tekst uit en pas opvulling, randkleuren en lijndiktes aan. |
| **Claude-artefacten** | Bewaar artefacten in de kluis. Folio herkent ze en markeert ze met een `claude`-badge. |
| **MCP-server** | Laat Claude Code, Codex, Cursor en andere agents via 25 tools met je notities werken. |
| [**Zoeken op bestandstype**](../../Docs/Images/file-types.png) | Druk op `⌘P` en typ `.` om alle ondersteunde extensies te zien. Typ `.xlsx` om werkmappen te vinden. |

## Claude-artefacten en HTML-pagina’s

![Een HTML-artefact, geopend als volledige pagina, met een claude-badge in de notitielijst](../../Docs/Images/artifact.png)

Vraag Claude om een artefact in Folio te bewaren en het wordt een `.html`-bestand in je kluis. Folio leest de metadata in het bestand, toont een oranje `claude`-badge in de notitielijst en opent het artefact als volledige pagina. Je kunt er vanuit een notitie naar linken met `[[Sales Dashboard.html]]`.

Scripts en netwerktoegang staan uit totdat je ze voor een bestand toestaat. Een ouder artefact dat je er zelf in kopieert, heeft mogelijk geen metadata en dus geen badge.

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
- `⇧⌘H` vergelijkt eerdere versies en zet ze terug.

![Een tag zoeken](../../Docs/Images/tags.png)

## Je bestanden blijven van jou

- Folio controleert een bestand opnieuw voordat het wordt bewaard en overschrijft geen wijziging van een andere app.
- Notities, zoekindex en geschiedenis blijven op je Mac. Folio heeft geen accounts en geen clouddienst.
- De interface is beschikbaar in 29 talen en volgt de taal van je Mac.

## Toekomstplannen

We onderzoeken de volgende ideeën. Er zijn nog geen releasedatums vastgesteld.

- **AI-agenten in Folio.** Vraag een agent om gerelateerde notities te zoeken of wijzigingen voor te stellen, rechtstreeks in Folio.
- **Mobiele app.** Lees en bewerk je notities op je telefoon.
- **Ondersteuning voor Windows.** Open je vault en bewerk notities in Folio voor Windows.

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
