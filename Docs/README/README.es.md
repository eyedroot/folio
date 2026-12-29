<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Icono de Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Escribe notas Markdown y edita libros de Excel (<code>.xlsx</code>) en una aplicación nativa para macOS.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Descargar Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.11">v0.1.11</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · Español · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Una nota en Folio con una imagen, un destacado y una lista de verificación](../../Docs/Images/notes.png)

Abre una carpeta del Mac como bóveda de Folio. Tus archivos permanecen en su ubicación, incluidas las notas de una bóveda de Obsidian o de iCloud Drive.

## Libros de Excel (`.xlsx`)

En el menú del lápiz, elige una nota de Markdown o un libro de Excel. Pulsa `⇧⌘N` para crear un libro o abre un archivo `.xlsx` desde la misma lista que tus notas. En este presupuesto trimestral, la celda `E8` suma seis categorías con `=SUM(E2:E7)`. Al cambiar un gasto, se actualizan el total y los porcentajes.

![Q4 Budget.xlsx en Folio con la fórmula de E8 y el total calculado](../../Docs/Images/spreadsheet.png)

[Descargar el libro de ejemplo (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.11/Q4-Budget.xlsx)

En los libros creados en Folio puedes añadir hojas, cambiar el ancho de las columnas, dar formato a las celdas y calcular fórmulas como `SUM`, `AVERAGE` e `IF`. Los archivos también se abren en Excel y Numbers. Selecciona un rango y pulsa `⌘1` para darle formato o elige Insertar → Gráfico para representar los datos.

En los libros guardados por otras aplicaciones, Folio conserva el formato original en el archivo y solo permite editar los valores de las celdas. Bloquea los guardados que no sean seguros, incluidos los cambios en libros con fórmulas compartidas o matriciales.

## Archivos compatibles

| Formato | Extensiones | En Folio |
| --- | --- | --- |
| Markdown | `.md` | Lee y edita notas visualmente o como código Markdown. |
| Excel | `.xlsx` | Crea y edita libros con fórmulas y formato. |
| HTML | `.html`, `.htm` | Consulta páginas. Los scripts y el acceso a la red están desactivados por defecto. |
| PDF | `.pdf` | Lee, busca, amplía y sigue enlaces a páginas como `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Lee con resaltado de sintaxis y números de línea. Alterna entre la vista de código y la vista con sangría. |
| CSV | `.csv` | Consulta filas y columnas. Las fórmulas permanecen como texto. |
| Excel 97–2003 | `.xls` | Previsualiza el libro con Vista rápida de macOS. |

Las notas Markdown se abren en Folio. En [**Ajustes → Apertura de archivos**](../../Docs/Images/file-opening.png), elige Folio o la app predeterminada del Mac para los otros 6 tipos de archivo (HTML incluye .html y .htm). Solo Markdown y XLSX permiten la edición. Haz clic derecho en un archivo para usar la otra app una vez.

## Aspectos destacados

| | |
| --- | --- |
| **Varias bóvedas** | Mantén abiertas las carpetas de trabajo y personales y cambia entre ellas en la barra lateral. |
| **Tablas en notas** | Arrastra filas y columnas para cambiar su orden. Combina celdas, alinea el texto y ajusta los rellenos, los colores de los bordes y el grosor de las líneas. |
| **Artefactos de Claude** | Guarda artefactos en el baúl. Folio los reconoce y los marca con un distintivo `claude`. |
| **Servidor MCP** | Permite que Claude Code, Codex, Cursor y otros agentes trabajen con tus notas mediante 25 herramientas. |
| [**Buscar por tipo de archivo**](../../Docs/Images/file-types.png) | Pulsa `⌘P` y escribe `.` para ver todas las extensiones compatibles. Escribe `.xlsx` para buscar libros. |

## Artefactos de Claude y páginas HTML

![Un artefacto HTML abierto como página completa, con un distintivo claude en la lista de notas](../../Docs/Images/artifact.png)

Pide a Claude que guarde un artefacto en Folio y se convertirá en un archivo `.html` de tu baúl. Folio lee los metadatos del archivo, muestra un distintivo naranja `claude` en la lista de notas y abre el artefacto como una página completa. Puedes enlazarlo desde una nota con `[[Sales Dashboard.html]]`.

Los scripts y el acceso a la red están desactivados hasta que los permitas para un archivo. Un artefacto antiguo que copies por tu cuenta puede no tener metadatos y, por lo tanto, tampoco distintivo.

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
- `⇧⌘H` compara y restaura versiones anteriores.

![Búsqueda de una etiqueta](../../Docs/Images/tags.png)

## Tus archivos siguen siendo tuyos

- Folio vuelve a comprobar un archivo antes de guardar y no sobrescribe un cambio hecho por otra app.
- Las notas, el índice de búsqueda y el historial se quedan en tu Mac. Folio no tiene cuentas ni servicio en la nube.
- La interfaz está disponible en 29 idiomas y sigue el idioma de tu Mac.

## Hoja de ruta

Estamos estudiando estas ideas. Aún no hay fechas de lanzamiento.

- **Agentes de IA en Folio.** Pídele a un agente que busque notas relacionadas o sugiera cambios desde el propio Folio.
- **Aplicación móvil.** Lee y edita tus notas en el teléfono.
- **Compatibilidad con Windows.** Abre tu bóveda y edita notas en Folio para Windows.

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
