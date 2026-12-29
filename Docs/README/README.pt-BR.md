<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ícone do Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Escreva notas Markdown e edite pastas de trabalho do Excel (<code>.xlsx</code>) em um app nativo para macOS.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Baixar Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.11">v0.1.11</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · Português (Brasil) · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Uma nota no Folio com uma imagem, um callout e um checklist](../../Docs/Images/notes.png)

Abra uma pasta do Mac como cofre do Folio. Seus arquivos permanecem onde estão, incluindo notas em um cofre do Obsidian ou no iCloud Drive.

## Pastas de trabalho do Excel (`.xlsx`)

No menu do lápis, escolha uma nota em Markdown ou uma pasta de trabalho do Excel. Pressione `⇧⌘N` para criar uma pasta de trabalho ou abra um arquivo `.xlsx` na mesma lista das suas notas. Neste orçamento trimestral, a célula `E8` soma seis categorias com `=SUM(E2:E7)`. Ao alterar uma despesa, o total e as porcentagens são atualizados.

![Q4 Budget.xlsx no Folio com a fórmula de E8 e o total calculado](../../Docs/Images/spreadsheet.png)

[Baixar a pasta de trabalho de exemplo (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.11/Q4-Budget.xlsx)

Nas pastas de trabalho criadas no Folio, você pode adicionar planilhas, alterar a largura das colunas, formatar células e calcular fórmulas como `SUM`, `AVERAGE` e `IF`. Os arquivos também abrem no Excel e no Numbers. Selecione um intervalo e pressione `⌘1` para formatá-lo ou escolha Inserir → Gráfico para criar um gráfico.

Em pastas de trabalho salvas por outros apps, o Folio preserva a formatação original no arquivo e limita a edição aos valores das células. Ele bloqueia salvamentos inseguros, incluindo alterações em pastas com fórmulas compartilhadas ou matriciais.

## Arquivos compatíveis

| Formato | Extensões | No Folio |
| --- | --- | --- |
| Markdown | `.md` | Leia e edite notas visualmente ou como código Markdown. |
| Excel | `.xlsx` | Crie e edite pastas de trabalho com fórmulas e formatação. |
| HTML | `.html`, `.htm` | Visualize páginas. Scripts e acesso à rede ficam desativados por padrão. |
| PDF | `.pdf` | Leia, pesquise, amplie e siga links para páginas como `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Leia com destaque de sintaxe e números de linha. Alterne entre as visualizações de código e indentada. |
| CSV | `.csv` | Veja linhas e colunas. Fórmulas permanecem como texto. |
| Excel 97–2003 | `.xls` | Visualize a pasta de trabalho com o Quick Look do macOS. |

As notas Markdown abrem no Folio. Em [**Ajustes → Abertura de arquivos**](../../Docs/Images/file-opening.png), escolha o Folio ou o app padrão do Mac para os outros 6 tipos de arquivo (HTML inclui .html e .htm). Apenas Markdown e XLSX permitem edição. Clique com o botão direito em um arquivo para usar o outro app uma vez.

## Destaques

| | |
| --- | --- |
| **Vários cofres** | Mantenha pastas pessoais e de trabalho abertas e alterne entre elas na barra lateral. |
| **Tabelas em notas** | Arraste linhas e colunas para reordená-las. Mescle células, alinhe o texto e ajuste preenchimentos, cores das bordas e espessuras das linhas. |
| **Artefatos do Claude** | Salve artefatos no cofre. O Folio os reconhece e os marca com um selo `claude`. |
| **Servidor MCP** | Deixe que o Claude Code, o Codex, o Cursor e outros agentes trabalhem com suas notas por meio de 25 ferramentas. |
| [**Buscar por tipo de arquivo**](../../Docs/Images/file-types.png) | Pressione `⌘P` e digite `.` para ver todas as extensões compatíveis. Digite `.xlsx` para encontrar pastas de trabalho. |

## Artefatos do Claude e páginas HTML

![Um artefato HTML aberto como página inteira, com um selo claude na lista de notas](../../Docs/Images/artifact.png)

Peça ao Claude para salvar um artefato no Folio e ele se torna um arquivo `.html` no seu cofre. O Folio lê os metadados do arquivo, mostra um selo laranja `claude` na lista de notas e abre o artefato como uma página inteira. Você pode criar um link para ele em uma nota com `[[Sales Dashboard.html]]`.

Os scripts e o acesso à rede ficam desativados até que você os permita para um arquivo. Um artefato antigo que você mesmo copiar pode não ter metadados e, portanto, ficar sem selo.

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
- `⇧⌘H` compara e restaura versões anteriores.

![Busca de uma etiqueta](../../Docs/Images/tags.png)

## Seus arquivos continuam sendo seus

- O Folio verifica o arquivo de novo antes de salvar e não sobrescreve uma alteração feita por outro app.
- As notas, o índice de busca e o histórico ficam no seu Mac. O Folio não tem conta nem serviço na nuvem.
- A interface está disponível em 29 idiomas e segue o idioma do seu Mac.

## Planos para o futuro

Estamos avaliando as ideias a seguir. Ainda não definimos datas de lançamento.

- **Agentes de IA no Folio.** Peça a um agente que encontre notas relacionadas ou sugira alterações diretamente no Folio.
- **Aplicativo para celular.** Leia e edite suas notas no celular.
- **Suporte ao Windows.** Abra seu cofre e edite notas no Folio para Windows.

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
