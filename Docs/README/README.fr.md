<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Icône de Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Notes, feuilles de calcul et pages web dans un seul dossier de fichiers ordinaires.<br>Une app native pour macOS, pensée d’abord pour Markdown.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · Français · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Une note dans Folio avec une image, un encadré et une liste de pointage](../../Docs/Images/notes.png)

Folio ouvre un dossier de votre Mac comme un coffre. Les notes sont des fichiers Markdown, les feuilles de calcul des fichiers Excel et les pages des fichiers HTML : toutes les autres apps peuvent donc continuer à les lire. Un coffre Obsidian existant ou un dossier iCloud Drive fonctionne tel quel.

## Points forts

| | |
| --- | --- |
| **Notes Markdown** | Modifiez en mode visuel ou dans la source. Les deux lisent et écrivent le même fichier `.md`. |
| **Feuilles de calcul Excel** | Créez et modifiez de vrais classeurs `.xlsx` avec des formules et des formats. |
| **Pages HTML** | Ouvrez des fichiers `.html` en pleine page à côté de vos notes. |
| **Artefacts Claude** | Enregistrez des artefacts dans le coffre. Folio les reconnaît et les signale par un badge `claude`. |
| **Serveur MCP** | Laissez Claude Code, Codex, Cursor et d’autres agents travailler avec vos notes grâce à 24 outils. |
| **Rapide et léger** | Environ 90 Mio de mémoire au repos, mesurés avec une version Release. |

## Artefacts Claude et pages HTML

![Un artefact HTML ouvert en pleine page, avec un badge claude dans la liste des notes](../../Docs/Images/artifact.png)

Demandez à Claude d’enregistrer un artefact dans Folio et il devient un fichier `.html` dans votre coffre. Folio lit les métadonnées du fichier, affiche un badge orange `claude` dans la liste des notes et ouvre l’artefact en pleine page. Vous pouvez créer un lien vers lui depuis une note avec `[[Sales Dashboard.html]]`.

Les scripts et l’accès au réseau sont désactivés tant que vous ne les autorisez pas pour un fichier. Un ancien artefact que vous copiez vous-même peut ne pas avoir de métadonnées, et donc pas de badge.

## Feuilles de calcul Excel

![Un classeur de budget avec des formules](../../Docs/Images/spreadsheet.png)

Appuyez sur `⇧⌘N` pour créer un classeur. C’est un vrai fichier Excel, qui s’ouvre aussi dans Numbers. Folio calcule les formules courantes comme `SUM`, `AVERAGE` et `IF`. Si un classeur comporte des parties qui ne peuvent pas être modifiées sans risque, Folio conserve l’original.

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
- `⌘H` compare et restaure les versions précédentes.

![Recherche d’un tag](../../Docs/Images/tags.png)

## Vos fichiers restent les vôtres

- Folio vérifie de nouveau un fichier avant de l’enregistrer et n’écrase pas une modification faite par une autre app.
- Les notes, l’index de recherche et l’historique restent sur votre Mac. Folio n’a ni compte ni service cloud.
- L’interface est disponible en 29 langues et suit la langue de votre Mac.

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
