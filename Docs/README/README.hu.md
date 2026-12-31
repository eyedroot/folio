<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio ikon"></p>
<h1 align="center">Folio</h1>
<p align="center">Írjon Markdown-jegyzeteket és szerkesszen Excel-munkafüzeteket (<code>.xlsx</code>) egy natív macOS-alkalmazásban.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Folio letöltése</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.13">v0.1.13</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · Magyar · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Jegyzet a Folio alkalmazásban képpel, kiemelt blokkal és ellenőrzőlistával](../../Docs/Images/notes.png)

Nyisson meg egy Macen lévő mappát Folio-tárolóként. A fájlok az eredeti helyükön maradnak, beleértve az Obsidian-tárolóban vagy az iCloud Drive-ban lévő jegyzeteket is.

## Excel-munkafüzetek (`.xlsx`)

A ceruza menüjében Markdown-jegyzetet vagy Excel-munkafüzetet választhat. Új munkafüzethez nyomja meg a `⇧⌘N` billentyűket, vagy nyisson meg egy `.xlsx` fájlt a jegyzetek listájából. Ebben a negyedéves költségvetésben az `E8` cella hat kategóriát ad össze a `=SUM(E2:E7)` képlettel. Egy kiadás módosításakor az összeg és a százalékok is frissülnek.

![Q4 Budget.xlsx a Folióban az E8 képletével és a kiszámított összeggel](../../Docs/Images/spreadsheet.png)

[Mintamunkafüzet letöltése (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.13/Q4-Budget.xlsx)

A Folióban létrehozott munkafüzetekhez lapokat adhat, módosíthatja az oszlopok szélességét, formázhatja a cellákat, és kiszámíthat olyan képleteket, mint a `SUM`, az `AVERAGE` és az `IF`. A fájlok Excelben és Numbersben is megnyithatók. Jelöljön ki egy tartományt, majd a formázáshoz nyomja meg a `⌘1` billentyűket. Diagramhoz válassza a Beszúrás → Diagram parancsot.

Más alkalmazásokkal mentett munkafüzetek esetén a Folio megőrzi az eredeti formázást a fájlban, és csak a cellaértékek szerkesztését engedi. Megakadályozza a nem biztonságos mentést, például megosztott vagy tömbképleteket tartalmazó munkafüzetek módosításakor.

## Támogatott fájlok

| Formátum | Kiterjesztések | A Folióban |
| --- | --- | --- |
| Markdown | `.md` | Jegyzetek olvasása és szerkesztése vizuálisan vagy Markdown-forrásként. |
| Excel | `.xlsx` | Munkafüzetek létrehozása és szerkesztése képletekkel és formázással. |
| HTML | `.html`, `.htm` | Oldalak megtekintése. A szkriptek és a hálózati hozzáférés alapértelmezésben ki vannak kapcsolva. |
| PDF | `.pdf` | Olvasás, keresés, nagyítás és oldalhivatkozások követése, például `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Olvasás szintaxiskiemeléssel és sorszámokkal; váltás a forrás és a behúzott nézet között. |
| CSV | `.csv` | Sorok és oszlopok megtekintése. A képletek szövegként maradnak meg. |
| Excel 97–2003 | `.xls` | Munkafüzet előnézete a macOS Gyorsnézet funkciójával. |

A Markdown-jegyzetek a Folióban nyílnak meg. A [**Beállítások → Fájlok megnyitása**](../../Docs/Images/file-opening.png) menüpontban választhatja ki a Foliót vagy a Mac alapértelmezett appját a másik 6 fájltípushoz (a HTML a .html és a .htm kiterjesztést is tartalmazza). Csak a Markdown és az XLSX szerkeszthető. A másik app egyszeri használatához kattintson jobb gombbal egy fájlra.

## Fő jellemzők

| | |
| --- | --- |
| **Több tároló** | Munkahelyi és személyes mappák együttes megnyitása és váltás közöttük az oldalsávon. |
| **Táblázatok a jegyzetekben** | Húzással rendezze át a sorokat és oszlopokat. Egyesítsen cellákat, igazítsa a szöveget, és állítsa a kitöltést, a szegélyek színét és a vonalvastagságot. |
| **Claude artefaktumok** | Mentse az artefaktumokat a tárolóba. A Folio felismeri és `claude` jelvénnyel jelöli meg őket. |
| **MCP-szerver** | Engedje, hogy a Claude Code, a Codex, a Cursor és más ügynökök 25 eszközön keresztül dolgozzanak a jegyzeteivel. |
| [**Keresés fájltípus szerint**](../../Docs/Images/file-types.png) | Nyomja meg a `⌘P` billentyűket, majd írjon `.` karaktert a támogatott kiterjesztések megjelenítéséhez. A `.xlsx` megadásával munkafüzeteket kereshet. |

## Claude artefaktumok és HTML-oldalak

![Teljes oldalként megnyitott HTML-artefaktum, claude jelvénnyel a jegyzetlistában](../../Docs/Images/artifact.png)

Kérje meg Claude-ot, hogy mentsen egy artefaktumot a Folio alkalmazásba, és az `.html` fájlként jelenik meg a tárolójában. A Folio beolvassa a fájl metaadatait, narancssárga `claude` jelvényt mutat a jegyzetlistában, és teljes oldalként nyitja meg az artefaktumot. Egy jegyzetből a `[[Sales Dashboard.html]]` hivatkozással linkelhet rá.

A parancsfájlok és a hálózati hozzáférés ki vannak kapcsolva, amíg egy adott fájlnál nem engedélyezi őket. Egy régebbi, saját maga által bemásolt artefaktumnak lehet, hogy nincsenek metaadatai, és így jelvénye sem.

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
- A `⇧⌘H` összehasonlítja és visszaállítja a korábbi verziókat.

![Címke keresése](../../Docs/Images/tags.png)

## A fájljai az Önéi maradnak

- A Folio mentés előtt újra ellenőrzi a fájlt, és nem írja felül a más alkalmazásból származó módosítást.
- A jegyzetek, a keresési index és az előzmények a Macjén maradnak. A Folio alkalmazásnak nincs fiókja és felhőszolgáltatása.
- A felület 29 nyelven érhető el, és a Mac nyelvét követi.

## Fejlesztési tervek

Az alábbi lehetőségeket mérlegeljük. A megjelenési időpontokat még nem tűztük ki.

- **MI-ügynökök a Folióban.** Kérjen meg egy ügynököt közvetlenül a Folióban, hogy keressen kapcsolódó jegyzeteket vagy javasoljon módosításokat.
- **Mobilalkalmazás.** Olvassa és szerkessze jegyzeteit a telefonján.
- **Windows-támogatás.** Nyissa meg tárolóját és szerkessze jegyzeteit a Folio Windows-verziójában.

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
