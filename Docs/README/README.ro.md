<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Pictograma Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Notițe, foi de calcul și pagini web într-un singur dosar cu fișiere obișnuite.<br>O aplicație nativă pentru macOS, care pune Markdown pe primul loc.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · Română · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![O notiță în Folio cu o imagine, o casetă și o listă de control](../../Docs/Images/notes.png)

Folio deschide un dosar de pe Mac ca seif. Notițele sunt fișiere Markdown, foile de calcul sunt fișiere Excel, iar paginile sunt fișiere HTML, așa că orice altă aplicație le poate citi în continuare. Un seif Obsidian existent sau un dosar din iCloud Drive funcționează așa cum este.

## Funcții principale

| | |
| --- | --- |
| **Notițe Markdown** | Editați vizual sau în sursă. Ambele moduri citesc și scriu același fișier `.md`. |
| **Foi de calcul Excel** | Creați și editați registre de lucru `.xlsx` reale, cu formule și formatare. |
| **Pagini HTML** | Deschideți fișiere `.html` ca pagini complete, alături de notițe. |
| **Artefacte Claude** | Salvați artefacte în seif. Folio le recunoaște și le marchează cu o insignă `claude`. |
| **Server MCP** | Permiteți ca Claude Code, Codex, Cursor și alți agenți să lucreze cu notițele dvs. prin 24 de instrumente. |
| **Rapidă și ușoară** | Aproximativ 90 MiB de memorie în repaus, măsurat pe o compilare Release. |

## Artefacte Claude și pagini HTML

![Un artefact HTML deschis ca pagină completă, cu o insignă claude în lista de notițe](../../Docs/Images/artifact.png)

Cereți-i lui Claude să salveze un artefact în Folio, iar acesta devine un fișier `.html` în seiful dvs. Folio citește metadatele din fișier, afișează o insignă portocalie `claude` în lista de notițe și deschide artefactul ca pagină completă. Puteți crea un link către el dintr-o notiță cu `[[Sales Dashboard.html]]`.

Scripturile și accesul la rețea sunt dezactivate până când le permiteți pentru un fișier. Un artefact mai vechi, copiat manual, poate să nu aibă metadate și, prin urmare, nici insignă.

## Foi de calcul Excel

![Un registru de lucru pentru buget, cu formule](../../Docs/Images/spreadsheet.png)

Apăsați `⇧⌘N` pentru a crea un registru de lucru. Este un fișier Excel real, care se deschide și în Numbers. Folio calculează formulele uzuale, precum `SUM`, `AVERAGE` și `IF`. Dacă un registru de lucru are părți care nu pot fi editate în siguranță, Folio păstrează originalul.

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
- `⌘H` compară și restaurează versiunile anterioare.

![Găsirea unui tag](../../Docs/Images/tags.png)

## Fișierele rămân ale dvs.

- Folio verifică din nou un fișier înainte de salvare și nu suprascrie o modificare făcută de altă aplicație.
- Notițele, indexul de căutare și istoricul rămân pe Mac. Folio nu are conturi și niciun serviciu cloud.
- Interfața este disponibilă în 29 de limbi și urmează limba Mac-ului dvs.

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
