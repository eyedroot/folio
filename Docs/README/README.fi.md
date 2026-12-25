<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folion kuvake"></p>
<h1 align="center">Folio</h1>
<p align="center">Muistiinpanot, laskentataulukot ja verkkosivut yhdessä kansiossa tavallisina tiedostoina.<br>Natiivi macOS-appi, jossa Markdown on etusijalla.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · Suomi · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Folion muistiinpano, jossa on kuva, huomiolaatikko ja tarkistuslista](../../Docs/Images/notes.png)

Folio avaa Macillasi olevan kansion holvina. Muistiinpanot ovat Markdown-tiedostoja, laskentataulukot Excel-tiedostoja ja sivut HTML-tiedostoja, joten kaikki muutkin apit voivat edelleen lukea niitä. Olemassa oleva Obsidian-holvi tai iCloud Drive -kansio toimii sellaisenaan.

## Kohokohdat

| | |
| --- | --- |
| **Markdown-muistiinpanot** | Muokkaa visuaalisesti tai lähdekoodissa. Molemmat lukevat ja kirjoittavat samaa `.md`-tiedostoa. |
| **Excel-laskentataulukot** | Luo ja muokkaa aitoja `.xlsx`-työkirjoja, joissa on kaavoja ja muotoiluja. |
| **HTML-sivut** | Avaa `.html`-tiedostoja kokonaisina sivuina muistiinpanojesi rinnalla. |
| **Claude-artefaktit** | Tallenna artefakteja holviin. Folio tunnistaa ne ja merkitsee ne `claude`-merkillä. |
| **MCP-palvelin** | Anna Claude Coden, Codexin, Cursorin ja muiden agenttien työskennellä muistiinpanojesi parissa 24 työkalun avulla. |
| **Nopea ja kevyt** | Noin 90 MiB muistia joutilaana, mitattu Release-koontiversiolla. |

## Claude-artefaktit ja HTML-sivut

![Kokonaisena sivuna avattu HTML-artefakti ja claude-merkki muistiinpanoluettelossa](../../Docs/Images/artifact.png)

Pyydä Claudea tallentamaan artefakti Folioon, niin siitä tulee `.html`-tiedosto holviisi. Folio lukee tiedoston metatiedot, näyttää muistiinpanoluettelossa oranssin `claude`-merkin ja avaa artefaktin kokonaisena sivuna. Voit linkittää siihen muistiinpanosta näin: `[[Sales Dashboard.html]]`.

Komentosarjat ja verkkoyhteys ovat pois käytöstä, kunnes sallit ne tiedostolle. Vanhemmassa artefaktissa, jonka kopioit itse, ei välttämättä ole metatietoja eikä siksi merkkiä.

## Excel-laskentataulukot

![Budjettityökirja, jossa on kaavoja](../../Docs/Images/spreadsheet.png)

Luo työkirja painamalla `⇧⌘N`. Se on aito Excel-tiedosto, joka avautuu myös Numbersissa. Folio laskee yleiset kaavat, kuten `SUM`, `AVERAGE` ja `IF`. Jos työkirjassa on osia, joita ei voi muokata turvallisesti, Folio säilyttää alkuperäisen.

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
- `⌘H` vertailee ja palauttaa aiempia versioita.

![Tunnisteen etsiminen](../../Docs/Images/tags.png)

## Tiedostosi pysyvät sinun

- Folio tarkistaa tiedoston uudelleen ennen tallentamista eikä korvaa toisessa apissa tehtyä muutosta.
- Muistiinpanot, hakemisto ja historia pysyvät Macillasi. Foliossa ei ole käyttäjätilejä eikä pilvipalvelua.
- Käyttöliittymä on saatavilla 29 kielellä ja noudattaa Macisi kieltä.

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
