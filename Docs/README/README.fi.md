<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folion kuvake"></p>
<h1 align="center">Folio</h1>
<p align="center">Kirjoita Markdown-muistiinpanoja ja muokkaa Excel-työkirjoja (<code>.xlsx</code>) yhdessä natiivissa macOS-apissa.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Lataa Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.11">v0.1.11</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · Suomi · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Folion muistiinpano, jossa on kuva, huomiolaatikko ja tarkistuslista](../../Docs/Images/notes.png)

Avaa Macin kansio Folio-holvina. Tiedostosi pysyvät paikallaan, myös Obsidian-holvin ja iCloud Driven muistiinpanot.

## Excel-työkirjat (`.xlsx`)

Valitse kynävalikosta Markdown-muistiinpano tai Excel-työkirja. Luo työkirja painamalla `⇧⌘N` tai avaa `.xlsx`-tiedosto samasta luettelosta kuin muistiinpanosi. Tässä neljännesvuosibudjetissa solu `E8` laskee kuusi luokkaa yhteen kaavalla `=SUM(E2:E7)`. Kun muutat kulua, summa ja prosenttiosuudet päivittyvät.

![Q4 Budget.xlsx Foliossa, E8:n kaava ja laskettu summa](../../Docs/Images/spreadsheet.png)

[Lataa esimerkkityökirja (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.11/Q4-Budget.xlsx)

Foliossa luomiisi työkirjoihin voit lisätä taulukoita, muuttaa sarakkeiden leveyttä, muotoilla soluja ja laskea kaavoja kuten `SUM`, `AVERAGE` ja `IF`. Tiedostot avautuvat myös Excelissä ja Numbersissa. Valitse solualue ja muotoile se painamalla `⌘1`. Voit luoda kaavion valitsemalla Lisää → Kaavio.

Muiden appien tallentamissa työkirjoissa Folio säilyttää tiedoston alkuperäisen muotoilun ja sallii vain soluarvojen muokkaamisen. Se estää turvattoman tallennuksen, myös muutokset työkirjoihin, joissa on jaettuja kaavoja tai matriisikaavoja.

## Tuetut tiedostot

| Muoto | Tiedostopäätteet | Foliossa |
| --- | --- | --- |
| Markdown | `.md` | Lue ja muokkaa muistiinpanoja visuaalisesti tai Markdown-lähteenä. |
| Excel | `.xlsx` | Luo ja muokkaa työkirjoja, joissa on kaavoja ja muotoiluja. |
| HTML | `.html`, `.htm` | Katsele sivuja. Komentosarjat ja verkkoyhteys ovat oletusarvoisesti poissa käytöstä. |
| PDF | `.pdf` | Lue, hae, lähennä ja seuraa sivulinkkejä, kuten `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Lue syntaksikorostuksen ja rivinumeroiden kanssa. Vaihda lähde- ja sisennetyn näkymän välillä. |
| CSV | `.csv` | Katsele rivejä ja sarakkeita. Kaavat säilyvät tekstinä. |
| Excel 97–2003 | `.xls` | Esikatsele työkirjaa macOS:n Pikatarkastelulla. |

Markdown-muistiinpanot avautuvat Foliossa. Valitse [**Asetukset → Tiedostojen avaaminen**](../../Docs/Images/file-opening.png) -kohdassa Folio tai Macin oletusappi muille 6 tiedostotyypille (HTML sisältää päätteet .html ja .htm). Vain Markdownia ja XLSX:ää voi muokata. Käytä toista appia kerran klikkaamalla tiedostoa oikealla painikkeella.

## Kohokohdat

| | |
| --- | --- |
| **Useita holveja** | Pidä työ- ja henkilökohtaiset kansiot auki yhdessä ja vaihda niiden välillä sivupalkissa. |
| **Muistiinpanojen taulukot** | Muuta rivien ja sarakkeiden järjestystä vetämällä. Yhdistä soluja, tasaa tekstiä ja säädä täyttöjä, reunojen värejä ja viivojen leveyksiä. |
| **Claude-artefaktit** | Tallenna artefakteja holviin. Folio tunnistaa ne ja merkitsee ne `claude`-merkillä. |
| **MCP-palvelin** | Anna Claude Coden, Codexin, Cursorin ja muiden agenttien työskennellä muistiinpanojesi parissa 25 työkalun avulla. |
| [**Hae tiedostotyypin mukaan**](../../Docs/Images/file-types.png) | Näytä kaikki tuetut tiedostopäätteet painamalla `⌘P` ja kirjoittamalla `.`. Etsi työkirjoja kirjoittamalla `.xlsx`. |

## Claude-artefaktit ja HTML-sivut

![Kokonaisena sivuna avattu HTML-artefakti ja claude-merkki muistiinpanoluettelossa](../../Docs/Images/artifact.png)

Pyydä Claudea tallentamaan artefakti Folioon, niin siitä tulee `.html`-tiedosto holviisi. Folio lukee tiedoston metatiedot, näyttää muistiinpanoluettelossa oranssin `claude`-merkin ja avaa artefaktin kokonaisena sivuna. Voit linkittää siihen muistiinpanosta näin: `[[Sales Dashboard.html]]`.

Komentosarjat ja verkkoyhteys ovat pois käytöstä, kunnes sallit ne tiedostolle. Vanhemmassa artefaktissa, jonka kopioit itse, ei välttämättä ole metatietoja eikä siksi merkkiä.

## Agentit ja MCP

![Agenttiyhteydet Asetuksissa](../../Docs/Images/mcp.png)

Folio sisältää MCP-palvelimen ja komentorivityökalun. Yhdistä Claude Code, Codex, Cursor, Antigravity, Grok tai OpenCode Asetuksissa ja valitse kansio sekä se, saako agentti kirjoittaa.

- Etsi muistiinpanoista, lue yksittäinen osio, seuraa linkkejä ja listaa tunnisteet tai tehtävät.
- Muuta osiota, tarkistuslistaa tai laskentataulukon soluja. Olemassa olevaan tekstiin tehtävät muutokset voi ensin esikatsella.
- Tallenna artefakteja sekä luo muistiinpanoja ja työkirjoja.
- Muistiinpanon teksti ennen kutakin muutosta säilyy versiohistoriassa.

Katso [agenttiopas](../../Docs/Agents.md) (koreaksi).

## Kirjoittaminen ja etsiminen

![Visuaalinen muokkaus ja Mermaid-kaavio tummassa ulkoasussa](../../Docs/Images/dark.png)

- Markdown tulee voimaan kirjoittaessasi, ja `/` avaa lohkovalikon.
- Huomiolaatikot, taulukot, koodilohkot ja Mermaid-kaaviot näkyvät muistiinpanossa.
- `⌘P` etsii muistiinpanoja, `⌘L` etsii kansioita ja `⇧⌘F` hakee holvin tekstistä.
- `#tags`-tunnisteet ryhmittelevät muistiinpanoja. Etsi tunniste aloittamalla `⌘P`-haku merkillä `#`.
- `⇧⌘H` vertailee ja palauttaa aiempia versioita.

![Tunnisteen etsiminen](../../Docs/Images/tags.png)

## Tiedostosi pysyvät sinun

- Folio tarkistaa tiedoston uudelleen ennen tallentamista eikä korvaa toisessa apissa tehtyä muutosta.
- Muistiinpanot, hakemisto ja historia pysyvät Macillasi. Foliossa ei ole käyttäjätilejä eikä pilvipalvelua.
- Käyttöliittymä on saatavilla 29 kielellä ja noudattaa Macisi kieltä.

## Kehityssuunnitelmat

Harkitsemme seuraavia ideoita. Julkaisuajankohtia ei ole vielä päätetty.

- **Tekoälyagentit Foliossa.** Pyydä agenttia etsimään aiheeseen liittyviä muistiinpanoja tai ehdottamaan muutoksia suoraan Foliossa.
- **Mobiilisovellus.** Lue ja muokkaa muistiinpanojasi puhelimella.
- **Windows-tuki.** Avaa holvisi ja muokkaa muistiinpanoja Folion Windows-versiossa.

## Lataus

[**Lataa Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Pura tiedosto ja siirrä Folio Ohjelmat-kansioon. Tarvitset macOS 15:n tai uudemman ja Macin, jossa on Applen siru. Appi on Applen notarisoima, ja se kertoo, kun uusi versio on saatavilla.

## Kääntäminen

Tarvitset macOS 15:n tai uudemman, Swift 6.2:n tai uudemman ja Xcoden.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` luo tiedoston `dist/release/Folio.app`.

## Lisätietoja

- [Käyttöopas](../../Docs/Guide.md) (englanniksi): kaikki ominaisuudet, pikanäppäimet ja rajoitukset
- [Osallistuminen](../../AGENTS.md) (englanniksi): tiedostoturvallisuuden ja muistinkäytön säännöt sekä testaaminen
- [Testausloki](../../Docs/Verification.md) (koreaksi)
