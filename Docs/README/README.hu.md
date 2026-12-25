<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio ikon"></p>
<h1 align="center">Folio</h1>
<p align="center">Jegyzetek, számolótáblák és weboldalak egyetlen mappában, hétköznapi fájlokként.<br>Natív, a Markdownt előtérbe helyező alkalmazás macOS-re.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · Magyar · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Jegyzet a Folio alkalmazásban képpel, kiemelt blokkal és ellenőrzőlistával](../../Docs/Images/notes.png)

A Folio a Mac egyik mappáját tárolóként nyitja meg. A jegyzetek Markdown-fájlok, a számolótáblák Excel-fájlok, az oldalak pedig HTML-fájlok, így bármely más alkalmazás továbbra is el tudja olvasni őket. Egy meglévő Obsidian-tároló vagy iCloud Drive-mappa változtatás nélkül használható.

## Fő jellemzők

| | |
| --- | --- |
| **Markdown-jegyzetek** | Szerkesszen vizuálisan vagy forrásnézetben. Mindkettő ugyanazt az `.md` fájlt olvassa és írja. |
| **Excel-számolótáblák** | Valódi `.xlsx` munkafüzeteket hozhat létre és szerkeszthet képletekkel és formázással. |
| **HTML-oldalak** | A `.html` fájlokat teljes oldalként nyithatja meg a jegyzetei mellett. |
| **Claude artefaktumok** | Mentse az artefaktumokat a tárolóba. A Folio felismeri és `claude` jelvénnyel jelöli meg őket. |
| **MCP-szerver** | Engedje, hogy a Claude Code, a Codex, a Cursor és más ügynökök 24 eszközön keresztül dolgozzanak a jegyzeteivel. |
| **Gyors és könnyű** | Tétlen állapotban körülbelül 90 MiB memória, Release-buildben mérve. |

## Claude artefaktumok és HTML-oldalak

![Teljes oldalként megnyitott HTML-artefaktum, claude jelvénnyel a jegyzetlistában](../../Docs/Images/artifact.png)

Kérje meg Claude-ot, hogy mentsen egy artefaktumot a Folio alkalmazásba, és az `.html` fájlként jelenik meg a tárolójában. A Folio beolvassa a fájl metaadatait, narancssárga `claude` jelvényt mutat a jegyzetlistában, és teljes oldalként nyitja meg az artefaktumot. Egy jegyzetből a `[[Sales Dashboard.html]]` hivatkozással linkelhet rá.

A parancsfájlok és a hálózati hozzáférés ki vannak kapcsolva, amíg egy adott fájlnál nem engedélyezi őket. Egy régebbi, saját maga által bemásolt artefaktumnak lehet, hogy nincsenek metaadatai, és így jelvénye sem.

## Excel-számolótáblák

![Költségvetési munkafüzet képletekkel](../../Docs/Images/spreadsheet.png)

Munkafüzet létrehozásához nyomja meg a `⇧⌘N` billentyűkombinációt. Ez valódi Excel-fájl, amely a Numbersben is megnyílik. A Folio kiszámítja az olyan gyakori képleteket, mint a `SUM`, az `AVERAGE` és az `IF`. Ha egy munkafüzetben vannak olyan részek, amelyek nem szerkeszthetők biztonságosan, a Folio megtartja az eredetit.

## Ügynökök és MCP

![Ügynökkapcsolatok a Beállításokban](../../Docs/Images/mcp.png)

A Folio MCP-szervert és parancssori eszközt is tartalmaz. A Beállításokban csatlakoztathatja a Claude Code, Codex, Cursor, Antigravity, Grok vagy OpenCode ügynököt, és kiválaszthatja a mappát, valamint azt, hogy az ügynök írhat-e.

- Kereshet a jegyzetek között, elolvashat egy szakaszt, követheti a hivatkozásokat, és listázhatja a címkéket vagy a feladatokat.
- Módosíthat egy szakaszt, ellenőrzőlistát vagy számolótábla-cellákat. A meglévő szöveg módosításai előbb megtekinthetők.
- Menthet artefaktumokat, és létrehozhat jegyzeteket és munkafüzeteket.
- A jegyzet minden módosítása előtti szöveg megmarad a verzióelőzményekben.

Lásd az [ügynök-útmutatót](../../Docs/Agents.md) (koreai nyelvű).

## Írás és keresés

![Vizuális szerkesztés Mermaid-diagrammal, sötét megjelenésben](../../Docs/Images/dark.png)

- A Markdown már gépelés közben érvényesül, a `/` pedig megnyitja a blokkok menüjét.
- A kiemelt blokkok, táblázatok, kódblokkok és Mermaid-diagramok a jegyzetben jelennek meg.
- A `⌘P` jegyzeteket, a `⌘L` mappákat keres, a `⇧⌘F` pedig a tároló szövegében keres.
- A `#tags` csoportosítják a jegyzeteket. Címke kereséséhez kezdje a `⌘P` mezőt `#` jellel.
- A `⌘H` összehasonlítja és visszaállítja a korábbi verziókat.

![Címke keresése](../../Docs/Images/tags.png)

## A fájljai az Önéi maradnak

- A Folio mentés előtt újra ellenőrzi a fájlt, és nem írja felül a más alkalmazásból származó módosítást.
- A jegyzetek, a keresési index és az előzmények a Macjén maradnak. A Folio alkalmazásnak nincs fiókja és felhőszolgáltatása.
- A felület 29 nyelven érhető el, és a Mac nyelvét követi.

## Letöltés

[**A Folio letöltése**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Csomagolja ki a fájlt, és helyezze a Foliót az Alkalmazások mappába. macOS 15 vagy újabb és Apple chippel rendelkező Mac szükséges. Az appot az Apple hitelesítette, és jelzi, ha új verzió érhető el.

## Fordítás forrásból

macOS 15 vagy újabb, Swift 6.2 vagy újabb és Xcode szükséges.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

A `make build` létrehozza a `dist/release/Folio.app` alkalmazást.

## További információk

- [Útmutató](../../Docs/Guide.md) (angol nyelvű): minden funkció, billentyűparancs és korlát
- [Közreműködés](../../AGENTS.md) (angol nyelvű): a fájlbiztonság és a memória szabályai, valamint a tesztelés módja
- [Tesztnapló](../../Docs/Verification.md) (koreai nyelvű)
