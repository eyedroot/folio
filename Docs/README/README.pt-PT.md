<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ícone do Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Escreva notas Markdown e edite livros do Excel (<code>.xlsx</code>) numa aplicação nativa para macOS.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Descarregar Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.13">v0.1.13</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · Português (Portugal) · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Uma nota no Folio com uma imagem, um callout e uma lista de verificação](../../Docs/Images/notes.png)

Abra uma pasta do Mac como cofre do Folio. Os ficheiros permanecem onde estão, incluindo notas num cofre do Obsidian ou no iCloud Drive.

## Livros do Excel (`.xlsx`)

No menu do lápis, escolha uma nota em Markdown ou um livro do Excel. Prima `⇧⌘N` para criar um livro ou abra um ficheiro `.xlsx` na mesma lista das suas notas. Neste orçamento trimestral, a célula `E8` soma seis categorias com `=SUM(E2:E7)`. Ao alterar uma despesa, o total e as percentagens são atualizados.

![Q4 Budget.xlsx no Folio com a fórmula de E8 e o total calculado](../../Docs/Images/spreadsheet.png)

[Descarregar o livro de exemplo (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.13/Q4-Budget.xlsx)

Nos livros criados no Folio, pode adicionar folhas, alterar a largura das colunas, formatar células e calcular fórmulas como `SUM`, `AVERAGE` e `IF`. Os ficheiros também abrem no Excel e no Numbers. Selecione um intervalo e prima `⌘1` para o formatar ou escolha Inserir → Gráfico para criar um gráfico.

Nos livros guardados por outras aplicações, o Folio preserva a formatação original no ficheiro e limita a edição aos valores das células. Bloqueia gravações inseguras, incluindo alterações em livros com fórmulas partilhadas ou matriciais.

## Ficheiros suportados

| Formato | Extensões | No Folio |
| --- | --- | --- |
| Markdown | `.md` | Leia e edite notas visualmente ou como código Markdown. |
| Excel | `.xlsx` | Crie e edite livros com fórmulas e formatação. |
| HTML | `.html`, `.htm` | Veja páginas. Os scripts e o acesso à rede estão desativados por predefinição. |
| PDF | `.pdf` | Leia, pesquise, amplie e siga ligações para páginas como `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Leia com destaque de sintaxe e números de linha. Alterne entre as vistas de código e indentada. |
| CSV | `.csv` | Veja linhas e colunas. As fórmulas permanecem como texto. |
| Excel 97–2003 | `.xls` | Pré-visualize o livro com o Quick Look do macOS. |

As notas Markdown abrem no Folio. Em [**Definições → Abertura de ficheiros**](../../Docs/Images/file-opening.png), escolha o Folio ou a aplicação predefinida do Mac para os outros 6 tipos de ficheiro (HTML inclui .html e .htm). Só Markdown e XLSX permitem edição. Clique num ficheiro com o botão direito para usar a outra aplicação uma vez.

## Destaques

| | |
| --- | --- |
| **Vários cofres** | Mantenha pastas pessoais e de trabalho abertas e alterne entre elas na barra lateral. |
| **Tabelas em notas** | Arraste linhas e colunas para alterar a ordem. Una células, alinhe o texto e ajuste preenchimentos, cores dos limites e espessuras das linhas. |
| **Artefactos do Claude** | Guarde artefactos no cofre. O Folio reconhece-os e assinala-os com um emblema `claude`. |
| **Servidor MCP** | Permita que o Claude Code, o Codex, o Cursor e outros agentes trabalhem com as suas notas através de 25 ferramentas. |
| [**Pesquisar por tipo de ficheiro**](../../Docs/Images/file-types.png) | Prima `⌘P` e escreva `.` para ver todas as extensões suportadas. Escreva `.xlsx` para encontrar livros. |

## Artefactos do Claude e páginas HTML

![Um artefacto HTML aberto como página completa, com um emblema claude na lista de notas](../../Docs/Images/artifact.png)

Peça ao Claude para guardar um artefacto no Folio e ele passa a ser um ficheiro `.html` no seu cofre. O Folio lê os metadados do ficheiro, mostra um emblema laranja `claude` na lista de notas e abre o artefacto como uma página completa. Pode criar uma ligação para ele a partir de uma nota com `[[Sales Dashboard.html]]`.

Os scripts e o acesso à rede estão desativados até que os permita para um ficheiro. Um artefacto mais antigo que copie manualmente pode não ter metadados e, por isso, ficar sem emblema.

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
- `⇧⌘H` compara e restaura versões anteriores.

![Pesquisa de uma etiqueta](../../Docs/Images/tags.png)

## Os seus ficheiros continuam a ser seus

- O Folio volta a verificar o ficheiro antes de guardar e não substitui uma alteração feita por outra app.
- As notas, o índice de pesquisa e o histórico ficam no seu Mac. O Folio não tem conta nem serviço na nuvem.
- A interface está disponível em 29 idiomas e segue o idioma do seu Mac.

## Planos para o futuro

Estamos a avaliar as seguintes ideias. Ainda não foram definidas datas de lançamento.

- **Agentes de IA no Folio.** Peça a um agente que encontre notas relacionadas ou sugira alterações diretamente no Folio.
- **Aplicação móvel.** Leia e edite as suas notas no telemóvel.
- **Suporte para Windows.** Abra o seu cofre e edite notas no Folio para Windows.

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
