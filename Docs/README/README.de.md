<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio-Symbol"></p>
<h1 align="center">Folio</h1>
<p align="center">Notizen, Tabellenblätter und Webseiten in einem Ordner mit gewöhnlichen Dateien.<br>Eine native App für macOS, die auf Markdown setzt.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · Deutsch · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Eine Notiz in Folio mit einem Bild, einem Callout und einer Checkliste](../../Docs/Images/notes.png)

Folio öffnet einen Ordner auf deinem Mac als Vault. Notizen sind Markdown-Dateien, Tabellenblätter sind Excel-Dateien und Seiten sind HTML-Dateien, sodass jede andere App sie weiterhin lesen kann. Ein vorhandener Obsidian-Vault oder ein Ordner in iCloud Drive funktioniert, so wie er ist.

## Highlights

| | |
| --- | --- |
| **Markdown-Notizen** | Visuell oder im Quelltext bearbeiten. Beides liest und schreibt dieselbe `.md`-Datei. |
| **Excel-Tabellenblätter** | Echte `.xlsx`-Arbeitsmappen mit Formeln und Formaten erstellen und bearbeiten. |
| **HTML-Seiten** | `.html`-Dateien als ganze Seiten neben deinen Notizen öffnen. |
| **Claude-Artefakte** | Artefakte im Vault sichern. Folio erkennt sie und kennzeichnet sie mit dem Abzeichen `claude`. |
| **MCP-Server** | Claude Code, Codex, Cursor und andere Agenten über 24 Werkzeuge mit deinen Notizen arbeiten lassen. |
| **Schnell und schlank** | Etwa 90 MiB Arbeitsspeicher im Leerlauf, gemessen mit einem Release-Build. |

## Claude-Artefakte und HTML-Seiten

![Ein HTML-Artefakt, als ganze Seite geöffnet, mit dem Abzeichen „claude“ in der Notizliste](../../Docs/Images/artifact.png)

Bitte Claude, ein Artefakt in Folio zu sichern, und es wird zu einer `.html`-Datei in deinem Vault. Folio liest die Metadaten in der Datei, zeigt in der Notizliste ein orangefarbenes Abzeichen `claude` und öffnet das Artefakt als ganze Seite. Aus einer Notiz kannst du mit `[[Sales Dashboard.html]]` darauf verlinken.

Skripte und Netzwerkzugriff sind ausgeschaltet, bis du sie für eine Datei erlaubst. Ein älteres Artefakt, das du selbst hineinkopierst, hat möglicherweise keine Metadaten und daher kein Abzeichen.

## Excel-Tabellenblätter

![Eine Budget-Arbeitsmappe mit Formeln](../../Docs/Images/spreadsheet.png)

Drücke `⇧⌘N`, um eine Arbeitsmappe zu erstellen. Sie ist eine echte Excel-Datei, die sich auch in Numbers öffnen lässt. Folio berechnet gängige Formeln wie `SUM`, `AVERAGE` und `IF`. Wenn eine Arbeitsmappe Teile enthält, die nicht sicher bearbeitet werden können, behält Folio das Original.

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
- `⌘H` vergleicht frühere Versionen und stellt sie wieder her.

![Einen Tag finden](../../Docs/Images/tags.png)

## Deine Dateien bleiben deine

- Folio prüft eine Datei vor dem Sichern erneut und überschreibt keine Änderung aus einer anderen App.
- Notizen, Suchindex und Verlauf bleiben auf deinem Mac. Folio hat keine Accounts und keinen Cloud-Dienst.
- Die Oberfläche ist in 29 Sprachen verfügbar und folgt der Sprache deines Mac.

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
