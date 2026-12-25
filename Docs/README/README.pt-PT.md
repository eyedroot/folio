<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ícone do Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Notas, folhas de cálculo e páginas web numa só pasta de ficheiros comuns.<br>Uma app nativa para macOS, com o Markdown em primeiro lugar.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · Português (Portugal) · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Uma nota no Folio com uma imagem, um callout e uma lista de verificação](../../Docs/Images/notes.png)

O Folio abre uma pasta do seu Mac como um cofre. As notas são ficheiros Markdown, as folhas de cálculo são ficheiros Excel e as páginas são ficheiros HTML, pelo que qualquer outra app continua a conseguir lê-los. Um cofre do Obsidian ou uma pasta do iCloud Drive que já tenha funciona tal como está.

## Destaques

| | |
| --- | --- |
| **Notas em Markdown** | Edite visualmente ou no código-fonte. Ambos os modos leem e escrevem o mesmo ficheiro `.md`. |
| **Folhas de cálculo Excel** | Crie e edite livros `.xlsx` verdadeiros, com fórmulas e formatos. |
| **Páginas HTML** | Abra ficheiros `.html` como páginas completas ao lado das suas notas. |
| **Artefactos do Claude** | Guarde artefactos no cofre. O Folio reconhece-os e assinala-os com um emblema `claude`. |
| **Servidor MCP** | Permita que o Claude Code, o Codex, o Cursor e outros agentes trabalhem com as suas notas através de 24 ferramentas. |
| **Rápido e leve** | Cerca de 90 MiB de memória em repouso, medidos com uma compilação Release. |

## Artefactos do Claude e páginas HTML

![Um artefacto HTML aberto como página completa, com um emblema claude na lista de notas](../../Docs/Images/artifact.png)

Peça ao Claude para guardar um artefacto no Folio e ele passa a ser um ficheiro `.html` no seu cofre. O Folio lê os metadados do ficheiro, mostra um emblema laranja `claude` na lista de notas e abre o artefacto como uma página completa. Pode criar uma ligação para ele a partir de uma nota com `[[Sales Dashboard.html]]`.

Os scripts e o acesso à rede estão desativados até que os permita para um ficheiro. Um artefacto mais antigo que copie manualmente pode não ter metadados e, por isso, ficar sem emblema.

## Folhas de cálculo Excel

![Um livro de orçamento com fórmulas](../../Docs/Images/spreadsheet.png)

Prima `⇧⌘N` para criar um livro. É um ficheiro Excel verdadeiro, que também abre no Numbers. O Folio calcula fórmulas comuns, como `SUM`, `AVERAGE` e `IF`. Se um livro tiver partes que não podem ser editadas em segurança, o Folio mantém o original.

## Agentes e MCP

![Ligações de agentes nas Definições](../../Docs/Images/mcp.png)

O Folio inclui um servidor MCP e uma ferramenta de linha de comandos. Ligue o Claude Code, o Codex, o Cursor, o Antigravity, o Grok ou o OpenCode nas Definições e escolha a pasta e se o agente pode escrever.

- Pesquisar notas, ler uma secção, seguir ligações e listar etiquetas ou tarefas.
- Alterar uma secção, uma lista de verificação ou células de uma folha de cálculo. As alterações a texto existente podem ser pré-visualizadas primeiro.
- Guardar artefactos e criar notas e livros.
- O texto anterior a cada alteração numa nota fica no histórico de versões.

Consulte o [guia de agentes](../../Docs/Agents.md) (em coreano).

## Escrever e encontrar

![Edição visual com um diagrama Mermaid no aspeto escuro](../../Docs/Images/dark.png)

- O Markdown é aplicado enquanto escreve, e `/` abre um menu de blocos.
- Os callouts, as tabelas, os blocos de código e os diagramas Mermaid aparecem na nota.
- `⌘P` encontra notas, `⌘L` encontra pastas e `⇧⌘F` pesquisa no texto do cofre.
- As `#tags` agrupam notas. Comece com `#` no `⌘P` para encontrar uma etiqueta.
- `⌘H` compara e restaura versões anteriores.

![Pesquisa de uma etiqueta](../../Docs/Images/tags.png)

## Os seus ficheiros continuam a ser seus

- O Folio volta a verificar o ficheiro antes de guardar e não substitui uma alteração feita por outra app.
- As notas, o índice de pesquisa e o histórico ficam no seu Mac. O Folio não tem conta nem serviço na nuvem.
- A interface está disponível em 29 idiomas e segue o idioma do seu Mac.

## Transferência

[**Transferir o Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Descomprima o ficheiro e mova o Folio para a pasta Aplicações. Precisa do macOS 15 ou posterior e de um Mac com chip da Apple. A app é autenticada pela Apple e avisa quando há uma nova versão.

## Compilação

Precisa do macOS 15 ou posterior, do Swift 6.2 ou posterior e do Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` cria `dist/release/Folio.app`.

## Mais informações

- [Guia](../../Docs/Guide.md) (em inglês): todas as funcionalidades, atalhos e limites
- [Como contribuir](../../AGENTS.md) (em inglês): regras de segurança dos ficheiros e de memória, e como testar
- [Registo de testes](../../Docs/Verification.md) (em coreano)
