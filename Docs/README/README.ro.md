<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Pictograma Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Scrie notițe Markdown și editează registre Excel (<code>.xlsx</code>) într-o aplicație nativă macOS.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Descarcă Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.14">v0.1.14</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · Română · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![O notiță în Folio cu o imagine, o casetă și o listă de control](../../Docs/Images/notes.png)

Deschide un dosar de pe Mac ca seif Folio. Fișierele rămân unde sunt, inclusiv notițele dintr-un seif Obsidian sau din iCloud Drive.

## Registre Excel (`.xlsx`)

Din meniul creionului, alege o notă Markdown sau un registru de lucru Excel. Apasă `⇧⌘N` pentru a crea un registru sau deschide un fișier `.xlsx` din aceeași listă cu notițele. În acest buget trimestrial, celula `E8` adună șase categorii cu `=SUM(E2:E7)`. Modifică o cheltuială, iar totalul și procentele se actualizează.

![Q4 Budget.xlsx în Folio cu formula pentru E8 și totalul calculat](../../Docs/Images/spreadsheet.png)

[Descarcă registrul de lucru exemplu (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.14/Q4-Budget.xlsx)

În registrele create în Folio poți adăuga foi, redimensiona coloane, formata celule și calcula formule precum `SUM`, `AVERAGE` și `IF`. Fișierele se deschid și în Excel și Numbers. Selectează un interval și apasă `⌘1` pentru a-l formata sau alege Inserați → Grafic pentru a crea o diagramă.

Pentru registrele salvate de alte aplicații, Folio păstrează formatarea originală în fișier și limitează editarea la valorile celulelor. Blochează salvările nesigure, inclusiv modificările registrelor cu formule partajate sau matriciale.

## Fișiere acceptate

| Format | Extensii | În Folio |
| --- | --- | --- |
| Markdown | `.md` | Citește și editează notițe vizual sau ca sursă Markdown. |
| Excel | `.xlsx` | Creează și editează registre cu formule și formatări. |
| HTML | `.html`, `.htm` | Vizualizează pagini. Scripturile și accesul la rețea sunt dezactivate implicit. |
| PDF | `.pdf` | Citește, caută, mărește și urmează linkuri către pagini precum `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Citește cu evidențierea sintaxei și numere de linie. Comută între vizualizarea sursei și cea indentată. |
| CSV | `.csv` | Vizualizează rânduri și coloane. Formulele rămân text. |
| Excel 97–2003 | `.xls` | Previzualizează registrul cu Quick Look din macOS. |

Notițele Markdown se deschid în Folio. În [**Configurări → Deschiderea fișierelor**](../../Docs/Images/file-opening.png), alege Folio sau aplicația implicită a Mac-ului pentru celelalte 6 tipuri de fișiere (HTML include .html și .htm). Doar Markdown și XLSX pot fi editate. Fă clic dreapta pe un fișier pentru a folosi cealaltă aplicație o singură dată.

## Funcții principale

| | |
| --- | --- |
| **Mai multe seifuri** | Păstrează deschise dosarele de lucru și personale și comută între ele în bara laterală. |
| **Tabele în notițe** | Trage pentru a reordona rândurile și coloanele. Unește celule, aliniază textul și ajustează umplerea, culorile bordurilor și grosimea liniilor. |
| **Artefacte Claude** | Salvați artefacte în seif. Folio le recunoaște și le marchează cu o insignă `claude`. |
| **Server MCP** | Permiteți ca Claude Code, Codex, Cursor și alți agenți să lucreze cu notițele dvs. prin 25 de instrumente. |
| [**Caută după tipul fișierului**](../../Docs/Images/file-types.png) | Apasă `⌘P` și scrie `.` pentru a vedea toate extensiile acceptate. Introdu `.xlsx` pentru a găsi registre. |

## Artefacte Claude și pagini HTML

![Un artefact HTML deschis ca pagină completă, cu o insignă claude în lista de notițe](../../Docs/Images/artifact.png)

Cereți-i lui Claude să salveze un artefact în Folio, iar acesta devine un fișier `.html` în seiful dvs. Folio citește metadatele din fișier, afișează o insignă portocalie `claude` în lista de notițe și deschide artefactul ca pagină completă. Puteți crea un link către el dintr-o notiță cu `[[Sales Dashboard.html]]`.

Scripturile și accesul la rețea sunt dezactivate până când le permiteți pentru un fișier. Un artefact mai vechi, copiat manual, poate să nu aibă metadate și, prin urmare, nici insignă.

## Agenți și MCP

![Conexiuni cu agenți în Configurări](../../Docs/Images/mcp.png)

Folio include un server MCP și un instrument în linie de comandă. Conectați Claude Code, Codex, Cursor, Antigravity, Grok sau OpenCode din Configurări și alegeți dosarul și dacă agentul are voie să scrie.

- Căutați în notițe, citiți o singură secțiune, urmați linkurile și listați tagurile sau sarcinile.
- Modificați o secțiune, o listă de control sau celule dintr-o foaie de calcul. Modificările textului existent pot fi previzualizate mai întâi.
- Salvați artefacte și creați notițe și registre de lucru.
- Textul de dinaintea fiecărei modificări a unei notițe rămâne în istoricul versiunilor.

Consultați [ghidul pentru agenți](../../Docs/Agents.md) (în coreeană).

## Scriere și căutare

![Editare vizuală cu o diagramă Mermaid, în aspect întunecat](../../Docs/Images/dark.png)

- Markdown are efect pe măsură ce tastați, iar `/` deschide un meniu de blocuri.
- Casetele, tabelele, blocurile de cod și diagramele Mermaid apar în notiță.
- `⌘P` găsește notițe, `⌘L` găsește dosare, iar `⇧⌘F` caută în textul seifului.
- `#tags` grupează notițele. Începeți cu `#` în `⌘P` pentru a găsi un tag.
- `⇧⌘H` compară și restaurează versiunile anterioare.

![Găsirea unui tag](../../Docs/Images/tags.png)

## Fișierele rămân ale dvs.

- Folio verifică din nou un fișier înainte de salvare și nu suprascrie o modificare făcută de altă aplicație.
- Notițele, indexul de căutare și istoricul rămân pe Mac. Folio nu are conturi și niciun serviciu cloud.
- Interfața este disponibilă în 29 de limbi și urmează limba Mac-ului dvs.

## Planuri

Explorăm următoarele idei. Datele de lansare nu au fost stabilite.

- **Agenți AI în aplicație.** Cere unui agent să găsească notițe asociate sau să sugereze modificări direct în Folio.
- **Aplicație mobilă.** Citește și editează notițele pe telefon.
- **Suport Windows.** Deschide seiful și editează notițe în Folio pe Windows.

## Descărcare

[**Descărcați Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Dezarhivați fișierul și mutați Folio în dosarul Aplicații. Aveți nevoie de macOS 15 sau mai nou și de un Mac cu cip Apple. Aplicația este notarizată de Apple și vă anunță când apare o versiune nouă.

## Compilare

Aveți nevoie de macOS 15 sau mai nou, Swift 6.2 sau mai nou și Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` creează `dist/release/Folio.app`.

## Mai multe

- [Ghid](../../Docs/Guide.md) (în engleză): toate funcțiile, scurtăturile și limitele
- [Contribuții](../../AGENTS.md) (în engleză): reguli pentru siguranța fișierelor și memorie și modul de testare
- [Jurnal de teste](../../Docs/Verification.md) (în coreeană)
