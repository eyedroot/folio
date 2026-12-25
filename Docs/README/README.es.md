<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Icono de Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Notas, hojas de cálculo y páginas web en una sola carpeta de archivos normales.<br>Una app nativa para macOS, con Markdown como base.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · Español · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Una nota en Folio con una imagen, un destacado y una lista de verificación](../../Docs/Images/notes.png)

Folio abre una carpeta de tu Mac como un baúl. Las notas son archivos Markdown, las hojas de cálculo son archivos Excel y las páginas son archivos HTML, así que cualquier otra app puede seguir leyéndolos. Un baúl de Obsidian o una carpeta de iCloud Drive que ya tengas funciona tal cual.

## Aspectos destacados

| | |
| --- | --- |
| **Notas en Markdown** | Edita de forma visual o en el código fuente. Ambos modos leen y escriben el mismo archivo `.md`. |
| **Hojas de cálculo Excel** | Crea y edita libros `.xlsx` reales con fórmulas y formatos. |
| **Páginas HTML** | Abre archivos `.html` como páginas completas junto a tus notas. |
| **Artefactos de Claude** | Guarda artefactos en el baúl. Folio los reconoce y los marca con un distintivo `claude`. |
| **Servidor MCP** | Permite que Claude Code, Codex, Cursor y otros agentes trabajen con tus notas mediante 24 herramientas. |
| **Rápida y ligera** | Unos 90 MiB de memoria en reposo, medidos con una compilación Release. |

## Artefactos de Claude y páginas HTML

![Un artefacto HTML abierto como página completa, con un distintivo claude en la lista de notas](../../Docs/Images/artifact.png)

Pide a Claude que guarde un artefacto en Folio y se convertirá en un archivo `.html` de tu baúl. Folio lee los metadatos del archivo, muestra un distintivo naranja `claude` en la lista de notas y abre el artefacto como una página completa. Puedes enlazarlo desde una nota con `[[Sales Dashboard.html]]`.

Los scripts y el acceso a la red están desactivados hasta que los permitas para un archivo. Un artefacto antiguo que copies por tu cuenta puede no tener metadatos y, por lo tanto, tampoco distintivo.

## Hojas de cálculo Excel

![Un libro de presupuesto con fórmulas](../../Docs/Images/spreadsheet.png)

Pulsa `⇧⌘N` para crear un libro. Es un archivo Excel real que también se abre en Numbers. Folio calcula fórmulas habituales como `SUM`, `AVERAGE` e `IF`. Si un libro tiene partes que no se pueden editar de forma segura, Folio conserva el original.

## Agentes y MCP

![Conexiones de agentes en Ajustes](../../Docs/Images/mcp.png)

Folio incluye un servidor MCP y una herramienta de línea de comandos. Conecta Claude Code, Codex, Cursor, Antigravity, Grok u OpenCode en Ajustes, y elige la carpeta y si el agente puede escribir.

- Buscar notas, leer una sección, seguir enlaces y listar etiquetas o tareas.
- Cambiar una sección, una lista de verificación o celdas de una hoja de cálculo. Los cambios en texto existente se pueden previsualizar antes.
- Guardar artefactos y crear notas y libros.
- El texto anterior a cada cambio en una nota se conserva en el historial de versiones.

Consulta la [guía de agentes](../../Docs/Agents.md) (en coreano).

## Escribir y encontrar

![Edición visual con un diagrama Mermaid en apariencia oscura](../../Docs/Images/dark.png)

- Markdown se aplica mientras escribes, y `/` abre un menú de bloques.
- Los destacados, las tablas, los bloques de código y los diagramas Mermaid aparecen en la nota.
- `⌘P` busca notas, `⌘L` busca carpetas y `⇧⌘F` busca en el texto del baúl.
- Las `#tags` agrupan las notas. Empieza con `#` en `⌘P` para buscar una etiqueta.
- `⌘H` compara y restaura versiones anteriores.

![Búsqueda de una etiqueta](../../Docs/Images/tags.png)

## Tus archivos siguen siendo tuyos

- Folio vuelve a comprobar un archivo antes de guardar y no sobrescribe un cambio hecho por otra app.
- Las notas, el índice de búsqueda y el historial se quedan en tu Mac. Folio no tiene cuentas ni servicio en la nube.
- La interfaz está disponible en 29 idiomas y sigue el idioma de tu Mac.

## Descarga

[**Descargar Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Descomprime el archivo y mueve Folio a la carpeta Aplicaciones. Necesitas macOS 15 o posterior y un Mac con chip de Apple. La app está certificada por Apple y te avisa cuando hay una versión nueva.

## Compilación

Necesitas macOS 15 o posterior, Swift 6.2 o posterior y Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` crea `dist/release/Folio.app`.

## Más información

- [Guía](../../Docs/Guide.md) (en inglés): todas las funciones, atajos y límites
- [Cómo contribuir](../../AGENTS.md) (en inglés): reglas sobre seguridad de los archivos y memoria, y cómo hacer pruebas
- [Registro de pruebas](../../Docs/Verification.md) (en coreano)
