<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Icona di Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Note, fogli di calcolo e pagine web in un’unica cartella di file ordinari.<br>Un’app nativa per macOS, che mette Markdown al primo posto.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · Italiano · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Una nota in Folio con un’immagine, un callout e un elenco di controllo](../../Docs/Images/notes.png)

Folio apre una cartella del tuo Mac come cassaforte. Le note sono file Markdown, i fogli di calcolo sono file Excel e le pagine sono file HTML, quindi tutte le altre app possono continuare a leggerli. Una cassaforte di Obsidian o una cartella di iCloud Drive già esistente funziona così com’è.

## In evidenza

| | |
| --- | --- |
| **Note in Markdown** | Modifica in modo visivo o nel sorgente. Entrambi leggono e scrivono lo stesso file `.md`. |
| **Fogli di calcolo Excel** | Crea e modifica vere cartelle di lavoro `.xlsx` con formule e formati. |
| **Pagine HTML** | Apri i file `.html` come pagine intere accanto alle tue note. |
| **Artefatti di Claude** | Salva gli artefatti nella cassaforte. Folio li riconosce e li contrassegna con un badge `claude`. |
| **Server MCP** | Permetti a Claude Code, Codex, Cursor e altri agenti di lavorare con le tue note tramite 24 strumenti. |
| **Veloce e leggera** | Circa 90 MiB di memoria a riposo, misurati con una build Release. |

## Artefatti di Claude e pagine HTML

![Un artefatto HTML aperto a pagina intera, con un badge claude nell’elenco delle note](../../Docs/Images/artifact.png)

Chiedi a Claude di salvare un artefatto in Folio e diventerà un file `.html` nella tua cassaforte. Folio legge i metadati nel file, mostra un badge arancione `claude` nell’elenco delle note e apre l’artefatto a pagina intera. Puoi collegarlo da una nota con `[[Sales Dashboard.html]]`.

Gli script e l’accesso alla rete sono disattivati finché non li consenti per un file. Un artefatto meno recente che copi tu potrebbe non avere metadati e quindi nessun badge.

## Fogli di calcolo Excel

![Una cartella di lavoro per il budget con formule](../../Docs/Images/spreadsheet.png)

Premi `⇧⌘N` per creare una cartella di lavoro. È un vero file Excel che si apre anche in Numbers. Folio calcola le formule più comuni, come `SUM`, `AVERAGE` e `IF`. Se una cartella di lavoro contiene parti che non possono essere modificate in sicurezza, Folio conserva l’originale.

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
- `⌘H` confronta e ripristina le versioni precedenti.

![Ricerca di un tag](../../Docs/Images/tags.png)

## I tuoi file restano tuoi

- Folio controlla di nuovo un file prima di salvarlo e non sovrascrive una modifica fatta da un’altra app.
- Note, indice di ricerca e cronologia restano sul tuo Mac. Folio non ha account né servizi cloud.
- L’interfaccia è disponibile in 29 lingue e segue la lingua del tuo Mac.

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
