<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio-Symbol"></p>
<h1 align="center">Folio</h1>
<p align="center">Schreibe Markdown-Notizen und bearbeite Excel-Arbeitsmappen (<code>.xlsx</code>) in einer nativen macOS-App.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Folio herunterladen</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.11">v0.1.11</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · Deutsch · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Eine Notiz in Folio mit einem Bild, einem Callout und einer Checkliste](../../Docs/Images/notes.png)

Öffne einen Ordner auf deinem Mac als Folio-Vault. Deine Dateien bleiben an ihrem Ort, auch Notizen in einem Obsidian-Vault oder iCloud Drive.

## Excel-Arbeitsmappen (`.xlsx`)

Wählen Sie im Menü mit dem Stiftsymbol eine Markdown-Notiz oder eine Excel-Arbeitsmappe aus. Drücke `⇧⌘N`, um eine Arbeitsmappe zu erstellen, oder öffne eine `.xlsx`-Datei aus derselben Liste wie deine Notizen. In diesem Quartalsbudget addiert Zelle `E8` sechs Kategorien mit `=SUM(E2:E7)`. Änderst du eine Ausgabe, werden Summe und Prozentwerte aktualisiert.

![Q4 Budget.xlsx in Folio mit der Formel für E8 und der berechneten Summe](../../Docs/Images/spreadsheet.png)

[Beispielarbeitsmappe herunterladen (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.11/Q4-Budget.xlsx)

In Arbeitsmappen, die du in Folio erstellst, kannst du Blätter hinzufügen, Spaltenbreiten ändern, Zellen formatieren und Formeln wie `SUM`, `AVERAGE` und `IF` berechnen. Die Dateien lassen sich auch in Excel und Numbers öffnen. Markieren Sie einen Bereich und drücken Sie `⌘1`, um ihn zu formatieren. Mit Einfügen → Diagramm erstellen Sie ein Diagramm.

Bei Arbeitsmappen aus anderen Apps erhält Folio die ursprüngliche Formatierung in der Datei und beschränkt Änderungen auf Zellwerte. Unsicheres Sichern wird verhindert, etwa bei Änderungen an Arbeitsmappen mit gemeinsam genutzten Formeln oder Matrixformeln.

## Unterstützte Dateien

| Format | Erweiterungen | In Folio |
| --- | --- | --- |
| Markdown | `.md` | Notizen visuell oder als Markdown-Quelltext lesen und bearbeiten. |
| Excel | `.xlsx` | Arbeitsmappen mit Formeln und Formatierung erstellen und bearbeiten. |
| HTML | `.html`, `.htm` | Seiten anzeigen. Skripte und Netzwerkzugriff sind standardmäßig ausgeschaltet. |
| PDF | `.pdf` | Lesen, suchen, zoomen und Links zu Seiten wie `[[Guide.pdf#page=2]]` folgen. |
| JSON | `.json` | Mit Syntaxhervorhebung und Zeilennummern lesen. Zwischen Quelltext und eingerückter Ansicht wechseln. |
| CSV | `.csv` | Zeilen und Spalten anzeigen. Formeln bleiben Text. |
| Excel 97–2003 | `.xls` | Arbeitsmappe mit macOS Quick Look anzeigen. |

Markdown-Notizen werden in Folio geöffnet. Unter [**Einstellungen → Dateien öffnen**](../../Docs/Images/file-opening.png) wählen Sie für die anderen 6 Dateitypen (HTML umfasst .html und .htm) Folio oder die Standard-App des Mac. Nur Markdown und XLSX lassen sich bearbeiten. Klicken Sie mit der rechten Maustaste auf eine Datei, um einmalig die andere App zu verwenden.

## Highlights

| | |
| --- | --- |
| **Mehrere Vaults** | Arbeits- und private Ordner gemeinsam öffnen und in der Seitenleiste wechseln. |
| **Tabellen in Notizen** | Ziehe Zeilen und Spalten an die gewünschte Position. Verbinde Zellen, richte Text aus und passe Füllungen, Rahmenfarben und Linienstärken an. |
| **Claude-Artefakte** | Artefakte im Vault sichern. Folio erkennt sie und kennzeichnet sie mit dem Abzeichen `claude`. |
| **MCP-Server** | Claude Code, Codex, Cursor und andere Agenten über 25 Werkzeuge mit deinen Notizen arbeiten lassen. |
| [**Nach Dateityp suchen**](../../Docs/Images/file-types.png) | Drücke `⌘P` und gib `.` ein, um alle unterstützten Erweiterungen zu sehen. Mit `.xlsx` findest du Arbeitsmappen. |

## Claude-Artefakte und HTML-Seiten

![Ein HTML-Artefakt, als ganze Seite geöffnet, mit dem Abzeichen „claude“ in der Notizliste](../../Docs/Images/artifact.png)

Bitte Claude, ein Artefakt in Folio zu sichern, und es wird zu einer `.html`-Datei in deinem Vault. Folio liest die Metadaten in der Datei, zeigt in der Notizliste ein orangefarbenes Abzeichen `claude` und öffnet das Artefakt als ganze Seite. Aus einer Notiz kannst du mit `[[Sales Dashboard.html]]` darauf verlinken.

Skripte und Netzwerkzugriff sind ausgeschaltet, bis du sie für eine Datei erlaubst. Ein älteres Artefakt, das du selbst hineinkopierst, hat möglicherweise keine Metadaten und daher kein Abzeichen.

## Agenten und MCP

![Agentenverbindungen in den Einstellungen](../../Docs/Images/mcp.png)

Folio enthält einen MCP-Server und ein Befehlszeilenwerkzeug. Verbinde Claude Code, Codex, Cursor, Antigravity, Grok oder OpenCode in den Einstellungen und wähle den Ordner und ob der Agent schreiben darf.

- Notizen durchsuchen, einen einzelnen Abschnitt lesen, Links folgen und Tags oder Aufgaben auflisten.
- Einen Abschnitt, eine Checkliste oder Zellen eines Tabellenblatts ändern. Änderungen an vorhandenem Text lassen sich vorher in der Vorschau ansehen.
- Artefakte sichern sowie Notizen und Arbeitsmappen erstellen.
- Der Text vor jeder Änderung an einer Notiz bleibt im Versionsverlauf erhalten.

Siehe die [Anleitung für Agenten](../../Docs/Agents.md) (Koreanisch).

## Schreiben und Finden

![Visuelles Bearbeiten mit einem Mermaid-Diagramm im dunklen Erscheinungsbild](../../Docs/Images/dark.png)

- Markdown wirkt schon beim Tippen, und `/` öffnet ein Menü mit Blöcken.
- Callouts, Tabellen, Codeblöcke und Mermaid-Diagramme erscheinen direkt in der Notiz.
- `⌘P` findet Notizen, `⌘L` findet Ordner und `⇧⌘F` durchsucht den Text des Vaults.
- `#tags` gruppieren Notizen. Beginne in `⌘P` mit `#`, um einen Tag zu finden.
- `⇧⌘H` vergleicht frühere Versionen und stellt sie wieder her.

![Einen Tag finden](../../Docs/Images/tags.png)

## Deine Dateien bleiben deine

- Folio prüft eine Datei vor dem Sichern erneut und überschreibt keine Änderung aus einer anderen App.
- Notizen, Suchindex und Verlauf bleiben auf deinem Mac. Folio hat keine Accounts und keinen Cloud-Dienst.
- Die Oberfläche ist in 29 Sprachen verfügbar und folgt der Sprache deines Mac.

## Roadmap

Wir prüfen die folgenden Ideen. Veröffentlichungstermine stehen noch nicht fest.

- **KI-Agenten in Folio.** Bitte einen Agenten direkt in Folio, passende Notizen zu finden oder Änderungen vorzuschlagen.
- **Mobile App.** Lies und bearbeite deine Notizen auf dem Smartphone.
- **Unterstützung für Windows.** Öffne deinen Vault und bearbeite deine Notizen in Folio für Windows.

## Download

[**Folio laden**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Entpacke die Datei und bewege Folio in den Ordner „Programme“. Du brauchst macOS 15 oder neuer und einen Mac mit Apple Chip. Die App ist von Apple notarisiert und meldet, wenn eine neue Version verfügbar ist.

## Selbst bauen

Du brauchst macOS 15 oder neuer, Swift 6.2 oder neuer und Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` erstellt `dist/release/Folio.app`.

## Mehr

- [Handbuch](../../Docs/Guide.md) (Englisch): alle Funktionen, Kurzbefehle und Grenzen
- [Mitwirken](../../AGENTS.md) (Englisch): Regeln für Dateisicherheit und Speicher und wie getestet wird
- [Testprotokoll](../../Docs/Verification.md) (Koreanisch)
