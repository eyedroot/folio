<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Icône de Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Rédigez des notes Markdown et modifiez des classeurs Excel (<code>.xlsx</code>) dans une application native macOS.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Télécharger Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.15">v0.1.15</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · Français · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Une note dans Folio avec une image, un encadré et une liste de pointage](../../Docs/Images/notes.png)

Ouvrez un dossier de votre Mac comme coffre Folio. Vos fichiers restent à leur emplacement, y compris les notes d’un coffre Obsidian ou d’iCloud Drive.

## Classeurs Excel (`.xlsx`)

Dans le menu du crayon, choisissez une note Markdown ou un classeur Excel. Appuyez sur `⇧⌘N` pour créer un classeur ou ouvrez un fichier `.xlsx` depuis la même liste que vos notes. Dans ce budget trimestriel, la cellule `E8` additionne six catégories avec `=SUM(E2:E7)`. Modifier une dépense actualise le total et les pourcentages.

![Q4 Budget.xlsx dans Folio avec la formule de E8 et le total calculé](../../Docs/Images/spreadsheet.png)

[Télécharger le classeur d’exemple (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.15/Q4-Budget.xlsx)

Dans les classeurs créés avec Folio, vous pouvez ajouter des feuilles, modifier la largeur des colonnes, mettre en forme les cellules et calculer des formules comme `SUM`, `AVERAGE` et `IF`. Les fichiers s’ouvrent aussi dans Excel et Numbers. Sélectionnez une plage et appuyez sur `⌘1` pour la mettre en forme ou choisissez Insérer → Graphique pour représenter les données.

Pour les classeurs enregistrés par d’autres applications, Folio conserve la mise en forme d’origine dans le fichier et limite les modifications aux valeurs des cellules. Il bloque les enregistrements risqués, notamment les modifications de classeurs contenant des formules partagées ou matricielles.

## Fichiers pris en charge

| Format | Extensions | Dans Folio |
| --- | --- | --- |
| Markdown | `.md` | Lisez et modifiez les notes visuellement ou en source Markdown. |
| Excel | `.xlsx` | Créez et modifiez des classeurs avec formules et mise en forme. |
| HTML | `.html`, `.htm` | Affichez les pages. Les scripts et l’accès au réseau sont désactivés par défaut. |
| PDF | `.pdf` | Lisez, recherchez, zoomez et suivez des liens vers une page comme `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Lisez avec coloration syntaxique et numéros de ligne. Alternez entre les vues source et indentée. |
| CSV | `.csv` | Affichez les lignes et colonnes. Les formules restent du texte. |
| Excel 97–2003 | `.xls` | Prévisualisez le classeur avec Coup d’œil de macOS. |

Les notes Markdown s’ouvrent dans Folio. Dans [**Réglages → Ouverture des fichiers**](../../Docs/Images/file-opening.png), choisissez Folio ou l’app par défaut du Mac pour les 6 autres types de fichiers (HTML regroupe .html et .htm). Seuls Markdown et XLSX peuvent être modifiés. Cliquez avec le bouton droit sur un fichier pour utiliser l’autre app une fois.

## Points forts

| | |
| --- | --- |
| **Plusieurs coffres** | Gardez ouverts vos dossiers professionnels et personnels et passez de l’un à l’autre dans la barre latérale. |
| **Tableaux dans les notes** | Faites glisser les lignes et les colonnes pour les réordonner. Fusionnez des cellules, alignez le texte et ajustez les remplissages, les couleurs des bordures et l’épaisseur des traits. |
| **Artefacts Claude** | Enregistrez des artefacts dans le coffre. Folio les reconnaît et les signale par un badge `claude`. |
| **Serveur MCP** | Laissez Claude Code, Codex, Cursor et d’autres agents travailler avec vos notes grâce à 25 outils. |
| [**Rechercher par type de fichier**](../../Docs/Images/file-types.png) | Appuyez sur `⌘P` et saisissez `.` pour voir toutes les extensions prises en charge. Saisissez `.xlsx` pour trouver les classeurs. |

## Artefacts Claude et pages HTML

![Un artefact HTML ouvert en pleine page, avec un badge claude dans la liste des notes](../../Docs/Images/artifact.png)

Demandez à Claude d’enregistrer un artefact dans Folio et il devient un fichier `.html` dans votre coffre. Folio lit les métadonnées du fichier, affiche un badge orange `claude` dans la liste des notes et ouvre l’artefact en pleine page. Vous pouvez créer un lien vers lui depuis une note avec `[[Sales Dashboard.html]]`.

Les scripts et l’accès au réseau sont désactivés tant que vous ne les autorisez pas pour un fichier. Un ancien artefact que vous copiez vous-même peut ne pas avoir de métadonnées, et donc pas de badge.

## Agents et MCP

![Connexions des agents dans les Réglages](../../Docs/Images/mcp.png)

Folio comprend un serveur MCP et un outil en ligne de commande. Connectez Claude Code, Codex, Cursor, Antigravity, Grok ou OpenCode dans les Réglages, puis choisissez le dossier et indiquez si l’agent peut écrire.

- Rechercher des notes, lire une section, suivre des liens et lister les tags ou les tâches.
- Modifier une section, une liste de pointage ou des cellules de feuille de calcul. Les modifications d’un texte existant peuvent d’abord être prévisualisées.
- Enregistrer des artefacts et créer des notes et des classeurs.
- Le texte précédant chaque modification d’une note reste dans l’historique des versions.

Consultez le [guide des agents](../../Docs/Agents.md) (en coréen).

## Écrire et retrouver

![Édition visuelle avec un diagramme Mermaid en apparence sombre](../../Docs/Images/dark.png)

- Markdown s’applique pendant la saisie, et `/` ouvre un menu de blocs.
- Les encadrés, les tableaux, les blocs de code et les diagrammes Mermaid apparaissent dans la note.
- `⌘P` trouve les notes, `⌘L` trouve les dossiers et `⇧⌘F` recherche dans le texte du coffre.
- Les `#tags` regroupent les notes. Commencez par `#` dans `⌘P` pour trouver un tag.
- `⇧⌘H` compare et restaure les versions précédentes.

![Recherche d’un tag](../../Docs/Images/tags.png)

## Vos fichiers restent les vôtres

- Folio vérifie de nouveau un fichier avant de l’enregistrer et n’écrase pas une modification faite par une autre app.
- Les notes, l’index de recherche et l’historique restent sur votre Mac. Folio n’a ni compte ni service cloud.
- L’interface est disponible en 29 langues et suit la langue de votre Mac.

## Feuille de route

Nous étudions les pistes suivantes. Aucune date de sortie n’est encore fixée.

- **Agents d’IA dans Folio.** Demandez à un agent de retrouver des notes sur le même sujet ou de suggérer des modifications directement dans Folio.
- **Application mobile.** Lisez et modifiez vos notes sur votre téléphone.
- **Prise en charge de Windows.** Ouvrez votre coffre et modifiez vos notes dans Folio pour Windows.

## Téléchargement

[**Télécharger Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Décompressez le fichier et placez Folio dans le dossier Applications. Il vous faut macOS 15 ou ultérieur et un Mac avec puce Apple. L’app est notariée par Apple et vous prévient lorsqu’une nouvelle version est disponible.

## Compilation

Il vous faut macOS 15 ou ultérieur, Swift 6.2 ou ultérieur et Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` crée `dist/release/Folio.app`.

## Pour aller plus loin

- [Guide](../../Docs/Guide.md) (en anglais) : toutes les fonctionnalités, les raccourcis et les limites
- [Contribuer](../../AGENTS.md) (en anglais) : les règles sur la sécurité des fichiers et la mémoire, et la façon de tester
- [Journal des tests](../../Docs/Verification.md) (en coréen)
