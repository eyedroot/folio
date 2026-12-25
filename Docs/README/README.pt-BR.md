<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ícone do Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Notas, planilhas e páginas web em uma única pasta de arquivos comuns.<br>Um app nativo para macOS, com o Markdown em primeiro lugar.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · Português (Brasil) · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Uma nota no Folio com uma imagem, um callout e um checklist](../../Docs/Images/notes.png)

O Folio abre uma pasta do seu Mac como um cofre. As notas são arquivos Markdown, as planilhas são arquivos Excel e as páginas são arquivos HTML, então qualquer outro app continua conseguindo lê-los. Um cofre do Obsidian ou uma pasta do iCloud Drive que você já tenha funciona do jeito que está.

## Destaques

| | |
| --- | --- |
| **Notas em Markdown** | Edite visualmente ou no código-fonte. Os dois modos leem e gravam o mesmo arquivo `.md`. |
| **Planilhas Excel** | Crie e edite pastas de trabalho `.xlsx` de verdade, com fórmulas e formatos. |
| **Páginas HTML** | Abra arquivos `.html` como páginas inteiras ao lado das suas notas. |
| **Artefatos do Claude** | Salve artefatos no cofre. O Folio os reconhece e os marca com um selo `claude`. |
| **Servidor MCP** | Deixe que o Claude Code, o Codex, o Cursor e outros agentes trabalhem com suas notas por meio de 24 ferramentas. |
| **Rápido e leve** | Cerca de 90 MiB de memória em repouso, medidos com uma compilação Release. |

## Artefatos do Claude e páginas HTML

![Um artefato HTML aberto como página inteira, com um selo claude na lista de notas](../../Docs/Images/artifact.png)

Peça ao Claude para salvar um artefato no Folio e ele se torna um arquivo `.html` no seu cofre. O Folio lê os metadados do arquivo, mostra um selo laranja `claude` na lista de notas e abre o artefato como uma página inteira. Você pode criar um link para ele em uma nota com `[[Sales Dashboard.html]]`.

Os scripts e o acesso à rede ficam desativados até que você os permita para um arquivo. Um artefato antigo que você mesmo copiar pode não ter metadados e, portanto, ficar sem selo.

## Planilhas Excel

![Uma pasta de trabalho de orçamento com fórmulas](../../Docs/Images/spreadsheet.png)

Pressione `⇧⌘N` para criar uma pasta de trabalho. É um arquivo Excel de verdade, que também abre no Numbers. O Folio calcula fórmulas comuns, como `SUM`, `AVERAGE` e `IF`. Se uma pasta de trabalho tiver partes que não podem ser editadas com segurança, o Folio mantém o original.

## Agentes e MCP

![Conexões de agentes nos Ajustes](../../Docs/Images/mcp.png)

O Folio inclui um servidor MCP e uma ferramenta de linha de comando. Conecte o Claude Code, o Codex, o Cursor, o Antigravity, o Grok ou o OpenCode nos Ajustes e escolha a pasta e se o agente pode gravar.

- Buscar notas, ler uma seção, seguir links e listar etiquetas ou tarefas.
- Alterar uma seção, um checklist ou células de uma planilha. Alterações em texto existente podem ser pré-visualizadas antes.
- Salvar artefatos e criar notas e pastas de trabalho.
- O texto anterior a cada alteração em uma nota fica no histórico de versões.

Consulte o [guia de agentes](../../Docs/Agents.md) (em coreano).

## Escrever e encontrar

![Edição visual com um diagrama Mermaid na aparência escura](../../Docs/Images/dark.png)

- O Markdown é aplicado enquanto você digita, e `/` abre um menu de blocos.
- Callouts, tabelas, blocos de código e diagramas Mermaid aparecem na nota.
- `⌘P` encontra notas, `⌘L` encontra pastas e `⇧⌘F` busca no texto do cofre.
- As `#tags` agrupam notas. Comece com `#` no `⌘P` para encontrar uma etiqueta.
- `⌘H` compara e restaura versões anteriores.

![Busca de uma etiqueta](../../Docs/Images/tags.png)

## Seus arquivos continuam sendo seus

- O Folio verifica o arquivo de novo antes de salvar e não sobrescreve uma alteração feita por outro app.
- As notas, o índice de busca e o histórico ficam no seu Mac. O Folio não tem conta nem serviço na nuvem.
- A interface está disponível em 29 idiomas e segue o idioma do seu Mac.

## Download

[**Baixar o Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Descompacte o arquivo e mova o Folio para a pasta Aplicativos. Você precisa do macOS 15 ou posterior e de um Mac com chip da Apple. O app é autenticado pela Apple e avisa quando há uma nova versão.

## Compilação

Você precisa do macOS 15 ou posterior, do Swift 6.2 ou posterior e do Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` cria `dist/release/Folio.app`.

## Mais informações

- [Guia](../../Docs/Guide.md) (em inglês): todos os recursos, atalhos e limites
- [Como contribuir](../../AGENTS.md) (em inglês): regras de segurança dos arquivos e de memória, e como testar
- [Registro de testes](../../Docs/Verification.md) (em coreano)
