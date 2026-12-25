<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio 아이콘"></p>
<h1 align="center">Folio</h1>
<p align="center">메모, 스프레드시트, 웹페이지를 평범한 파일로 한 폴더에 담습니다.<br>Markdown을 우선하는 macOS 네이티브 앱입니다.</p>

<p align="center"><a href="../../README.md">English</a> · 한국어 · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![사진, 콜아웃, 체크리스트가 있는 Folio의 메모](../../Docs/Images/notes.png)

Folio는 Mac의 폴더를 보관함으로 엽니다. 메모는 Markdown 파일, 스프레드시트는 Excel 파일, 페이지는 HTML 파일이므로 다른 앱에서도 그대로 읽을 수 있습니다. 기존 Obsidian 보관함이나 iCloud Drive 폴더도 그대로 사용할 수 있습니다.

## 주요 기능

| | |
| --- | --- |
| **Markdown 메모** | 위지윅으로 편집하거나 원문에서 편집합니다. 두 방식 모두 같은 `.md` 파일을 읽고 씁니다. |
| **Excel 스프레드시트** | 수식과 서식을 갖춘 실제 `.xlsx` 통합 문서를 만들고 편집합니다. |
| **HTML 페이지** | `.html` 파일을 메모 옆에서 전체 페이지로 엽니다. |
| **Claude 아티팩트** | 아티팩트를 보관함에 저장합니다. Folio가 이를 인식해 `claude` 배지로 표시합니다. |
| **MCP 서버** | Claude Code, Codex, Cursor 등의 에이전트가 24개 도구로 메모를 다룰 수 있습니다. |
| **빠르고 가벼움** | Release 빌드에서 측정한 유휴 메모리는 약 90 MiB입니다. |

## Claude 아티팩트와 HTML 페이지

![전체 페이지로 연 HTML 아티팩트와 메모 목록의 claude 배지](../../Docs/Images/artifact.png)

Claude에게 아티팩트를 Folio에 저장해 달라고 하면 보관함에 `.html` 파일로 저장됩니다. Folio는 파일의 메타데이터를 읽어 메모 목록에 주황색 `claude` 배지를 표시하고 아티팩트를 전체 페이지로 엽니다. 메모에서 `[[Sales Dashboard.html]]`로 링크할 수 있습니다.

스크립트와 네트워크 접근은 파일별로 허용하기 전까지 꺼져 있습니다. 직접 복사해 넣은 예전 아티팩트에는 메타데이터가 없어 배지가 표시되지 않을 수 있습니다.

## Excel 스프레드시트

![수식이 있는 예산 통합 문서](../../Docs/Images/spreadsheet.png)

`⇧⌘N`을 누르면 통합 문서를 만듭니다. Numbers에서도 열리는 실제 Excel 파일입니다. Folio는 `SUM`, `AVERAGE`, `IF` 같은 자주 쓰는 수식을 계산합니다. 통합 문서에 안전하게 편집할 수 없는 부분이 있으면 Folio는 원본을 그대로 둡니다.

## 에이전트와 MCP

![설정의 에이전트 연결](../../Docs/Images/mcp.png)

Folio에는 MCP 서버와 명령줄 도구가 들어 있습니다. 설정에서 Claude Code, Codex, Cursor, Antigravity, Grok, OpenCode를 연결하고, 폴더와 에이전트의 쓰기 허용 여부를 정합니다.

- 메모를 검색하고, 한 섹션을 읽고, 링크를 따라가고, 태그나 작업 목록을 봅니다.
- 섹션, 체크리스트, 스프레드시트 셀을 바꿉니다. 기존 텍스트의 변경은 먼저 미리 볼 수 있습니다.
- 아티팩트를 저장하고 메모와 통합 문서를 만듭니다.
- 메모를 바꿀 때마다 변경 전 내용이 수정 기록에 남습니다.

[에이전트 안내](../../Docs/Agents.md)를 참고하세요.

## 작성과 검색

![다크 모드에서 Mermaid 다이어그램이 있는 위지윅 편집](../../Docs/Images/dark.png)

- 입력하는 동안 Markdown이 적용되고, `/`를 누르면 블록 메뉴가 열립니다.
- 콜아웃, 표, 코드 블록, Mermaid 다이어그램이 메모 안에 표시됩니다.
- `⌘P`는 메모를, `⌘L`은 폴더를 찾고, `⇧⌘F`는 보관함의 본문을 검색합니다.
- `#태그`로 메모를 묶습니다. `⌘P`에서 `#`으로 시작하면 태그를 찾습니다.
- `⌘H`로 이전 버전을 비교하고 복원합니다.

![태그 찾기](../../Docs/Images/tags.png)

## 파일의 소유권은 사용자에게

- Folio는 저장하기 전에 파일을 다시 확인하며, 다른 앱에서 바꾼 내용을 덮어쓰지 않습니다.
- 메모, 검색 색인, 기록은 Mac에 남습니다. Folio에는 계정도 클라우드 서비스도 없습니다.
- 인터페이스는 29개 언어를 지원하며 Mac의 언어를 따릅니다.

## 다운로드

[**Folio 다운로드**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

압축을 풀고 Folio를 응용 프로그램 폴더로 옮깁니다. macOS 15 이상과 Apple Silicon을 탑재한 Mac이 필요합니다. Apple의 공증을 받은 앱이며, 새 버전이 나오면 알려 줍니다.

## 빌드

macOS 15 이상, Swift 6.2 이상, Xcode가 필요합니다.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build`는 `dist/release/Folio.app`을 만듭니다.

## 더 보기

- [안내서](../../Docs/Guide.ko.md): 모든 기능, 단축키, 제한 사항
- [기여하기](../../AGENTS.ko.md): 파일 안전과 메모리에 관한 규칙, 테스트 방법
- [테스트 기록](../../Docs/Verification.md)
