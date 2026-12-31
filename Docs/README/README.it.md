<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Icona di Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Scrivi note Markdown e modifica cartelle di lavoro Excel (<code>.xlsx</code>) in un’unica app nativa per macOS.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Scarica Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.14">v0.1.14</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · Italiano · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Una nota in Folio con un’immagine, un callout e un elenco di controllo](../../Docs/Images/notes.png)

Apri una cartella del Mac come archivio Folio. I file rimangono dove sono, incluse le note in un archivio Obsidian o in iCloud Drive.

## Cartelle di lavoro Excel (`.xlsx`)

Nel menu della matita, scegli una nota Markdown o una cartella di lavoro Excel. Premi `⇧⌘N` per creare una cartella di lavoro oppure apri un file `.xlsx` dallo stesso elenco delle note. In questo budget trimestrale, la cella `E8` somma sei categorie con `=SUM(E2:E7)`. Modificando una spesa, il totale e le percentuali si aggiornano.

![Q4 Budget.xlsx in Folio con la formula di E8 e il totale calcolato](../../Docs/Images/spreadsheet.png)

[Scarica la cartella di lavoro di esempio (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.14/Q4-Budget.xlsx)

Nelle cartelle di lavoro create in Folio puoi aggiungere fogli, modificare la larghezza delle colonne, formattare le celle e calcolare formule come `SUM`, `AVERAGE` e `IF`. I file si aprono anche in Excel e Numbers. Seleziona un intervallo e premi `⌘1` per formattarlo oppure scegli Inserisci → Grafico per creare un grafico.

Per le cartelle di lavoro salvate da altre app, Folio conserva la formattazione originale nel file e limita le modifiche ai valori delle celle. Blocca i salvataggi non sicuri, comprese le modifiche a cartelle con formule condivise o matriciali.

## File supportati

| Formato | Estensioni | In Folio |
| --- | --- | --- |
| Markdown | `.md` | Leggi e modifica le note visivamente o come sorgente Markdown. |
| Excel | `.xlsx` | Crea e modifica cartelle di lavoro con formule e formattazione. |
| HTML | `.html`, `.htm` | Visualizza le pagine. Script e accesso alla rete sono disattivati per impostazione predefinita. |
| PDF | `.pdf` | Leggi, cerca, ingrandisci e segui link a pagine come `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Leggi con evidenziazione della sintassi e numeri di riga. Passa dalla vista sorgente a quella rientrata. |
| CSV | `.csv` | Visualizza righe e colonne. Le formule restano testo. |
| Excel 97–2003 | `.xls` | Visualizza l’anteprima della cartella di lavoro con Quick Look di macOS. |

Le note Markdown si aprono in Folio. In [**Impostazioni → Apertura file**](../../Docs/Images/file-opening.png), scegli Folio o l’app di default del Mac per gli altri 6 tipi di file (HTML include .html e .htm). Solo Markdown e XLSX supportano la modifica. Fai clic destro su un file per usare l’altra app una volta.

## In evidenza

| | |
| --- | --- |
| **Più archivi** | Tieni aperte insieme le cartelle personali e di lavoro e passa da una all’altra nella barra laterale. |
| **Tabelle nelle note** | Trascina righe e colonne per riordinarle. Unisci le celle, allinea il testo e regola riempimenti, colori dei bordi e spessori delle linee. |
| **Artefatti di Claude** | Salva gli artefatti nella cassaforte. Folio li riconosce e li contrassegna con un badge `claude`. |
| **Server MCP** | Permetti a Claude Code, Codex, Cursor e altri agenti di lavorare con le tue note tramite 25 strumenti. |
| [**Cerca per tipo di file**](../../Docs/Images/file-types.png) | Premi `⌘P` e digita `.` per vedere tutte le estensioni supportate. Digita `.xlsx` per trovare le cartelle di lavoro. |

## Artefatti di Claude e pagine HTML

![Un artefatto HTML aperto a pagina intera, con un badge claude nell’elenco delle note](../../Docs/Images/artifact.png)

Chiedi a Claude di salvare un artefatto in Folio e diventerà un file `.html` nella tua cassaforte. Folio legge i metadati nel file, mostra un badge arancione `claude` nell’elenco delle note e apre l’artefatto a pagina intera. Puoi collegarlo da una nota con `[[Sales Dashboard.html]]`.

Gli script e l’accesso alla rete sono disattivati finché non li consenti per un file. Un artefatto meno recente che copi tu potrebbe non avere metadati e quindi nessun badge.

## Agenti e MCP

![Connessioni degli agenti in Impostazioni](../../Docs/Images/mcp.png)

Folio include un server MCP e uno strumento da riga di comando. Collega Claude Code, Codex, Cursor, Antigravity, Grok o OpenCode in Impostazioni, poi scegli la cartella e se l’agente può scrivere.

- Cercare note, leggere una sezione, seguire link ed elencare tag o attività.
- Modificare una sezione, un elenco di controllo o le celle di un foglio di calcolo. Le modifiche al testo esistente si possono vedere in anteprima.
- Salvare artefatti e creare note e cartelle di lavoro.
- Il testo precedente a ogni modifica di una nota resta nella cronologia delle versioni.

Consulta la [guida per gli agenti](../../Docs/Agents.md) (in coreano).

## Scrivere e trovare

![Modifica visiva con un diagramma Mermaid in aspetto scuro](../../Docs/Images/dark.png)

- Il Markdown viene applicato mentre scrivi, e `/` apre un menu di blocchi.
- Callout, tabelle, blocchi di codice e diagrammi Mermaid compaiono nella nota.
- `⌘P` trova le note, `⌘L` trova le cartelle e `⇧⌘F` cerca nel testo della cassaforte.
- I `#tags` raggruppano le note. Inizia con `#` in `⌘P` per trovare un tag.
- `⇧⌘H` confronta e ripristina le versioni precedenti.

![Ricerca di un tag](../../Docs/Images/tags.png)

## I tuoi file restano tuoi

- Folio controlla di nuovo un file prima di salvarlo e non sovrascrive una modifica fatta da un’altra app.
- Note, indice di ricerca e cronologia restano sul tuo Mac. Folio non ha account né servizi cloud.
- L’interfaccia è disponibile in 29 lingue e segue la lingua del tuo Mac.

## Progetti futuri

Stiamo valutando queste idee. Le date di rilascio non sono ancora state fissate.

- **Agenti IA in Folio.** Chiedi a un agente di trovare note correlate o suggerire modifiche direttamente in Folio.
- **App mobile.** Leggi e modifica le note sul telefono.
- **Supporto per Windows.** Apri il tuo archivio e modifica le note in Folio per Windows.

## Download

[**Scarica Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Decomprimi il file e sposta Folio nella cartella Applicazioni. Servono macOS 15 o successivo e un Mac con chip Apple. L’app è autenticata da Apple e ti avvisa quando è disponibile una nuova versione.

## Compilazione

Servono macOS 15 o successivo, Swift 6.2 o successivo e Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` crea `dist/release/Folio.app`.

## Altre informazioni

- [Guida](../../Docs/Guide.md) (in inglese): tutte le funzioni, le scorciatoie e i limiti
- [Come contribuire](../../AGENTS.md) (in inglese): le regole per la sicurezza dei file e la memoria, e come eseguire i test
- [Registro dei test](../../Docs/Verification.md) (in coreano)
