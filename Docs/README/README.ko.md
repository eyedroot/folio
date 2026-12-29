<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio 아이콘"></p>
<h1 align="center">Folio</h1>
<p align="center">Folio는 Markdown 메모와 Excel 통합 문서(<code>.xlsx</code>)를 한곳에서 편집하는 macOS 앱입니다.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Folio 다운로드</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.10">v0.1.10</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · 한국어 · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![사진, 콜아웃, 체크리스트가 있는 Folio의 메모](../../Docs/Images/notes.png)

Mac에서 메모를 보관하는 폴더를 열면 됩니다. Obsidian 보관함이나 iCloud Drive에 있는 파일도 옮길 필요가 없습니다.

## Excel 통합 문서(`.xlsx`)

연필 메뉴에서 Markdown 메모와 Excel 통합 문서 중 하나를 선택할 수 있습니다. `⇧⌘N`으로 새 통합 문서를 만들거나 메모 목록에서 `.xlsx` 파일을 열어 보세요. 아래 분기 예산표의 `E8` 셀은 `=SUM(E2:E7)` 수식으로 6개 항목의 지출을 합산합니다. 지출액을 바꾸면 합계와 항목별 비율도 달라집니다.

![Folio에서 연 Q4 Budget.xlsx의 E8 셀과 수식 입력줄, 계산된 합계](../../Docs/Images/spreadsheet.png)

[예제 통합 문서 다운로드 (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.10/Q4-Budget.xlsx)

Folio에서 만든 통합 문서에는 시트를 추가하고 열 너비와 셀 서식을 지정할 수 있습니다. `SUM`, `AVERAGE`, `IF` 같은 수식을 계산하며 저장한 파일은 Excel과 Numbers에서도 열립니다. 범위를 선택하고 `⌘1`을 누르면 셀 서식을 바꿀 수 있습니다. ‘삽입’ → ‘차트’에서 선택한 데이터를 차트로 만들 수 있습니다.

다른 앱에서 저장한 통합 문서는 원래 서식을 파일에 보존하고 셀 값만 편집할 수 있습니다. 공유 수식이나 배열 수식이 있어 원본이 손상될 수 있는 경우에는 저장을 차단합니다.

## 지원 파일

| 형식 | 확장자 | Folio에서 할 수 있는 일 |
| --- | --- | --- |
| Markdown | `.md` | 메모를 읽고 위지윅이나 Markdown 원문에서 편집합니다. |
| Excel | `.xlsx` | 통합 문서를 만들고 셀 값과 수식, 서식을 편집합니다. |
| HTML | `.html`, `.htm` | 웹페이지를 봅니다. 스크립트와 외부 연결은 기본으로 차단합니다. |
| PDF | `.pdf` | 본문을 검색하고 화면을 확대하거나 축소합니다. `[[Guide.pdf#page=2]]`처럼 링크에 페이지를 지정할 수 있습니다. |
| JSON | `.json` | 구문 강조와 줄 번호를 보면서 원문과 들여쓰기 보기를 전환합니다. |
| CSV | `.csv` | 행과 열로 나눠 봅니다. 수식은 계산하지 않고 문자로 표시합니다. |
| Excel 97–2003 | `.xls` | macOS 훑어보기로 통합 문서를 봅니다. |

Markdown 메모는 Folio에서 열립니다. [**설정 → 파일 열기**](../../Docs/Images/file-opening.png)에서 나머지 6개 형식별로 Folio와 Mac의 기본 앱 중 하나를 선택할 수 있습니다. `.html`과 `.htm`은 HTML로 묶어 설정합니다. Markdown과 XLSX는 편집할 수 있고 나머지는 읽기 전용입니다. 한 번만 다른 앱에서 열려면 목록에서 파일을 우클릭하세요.

## 주요 기능

| | |
| --- | --- |
| **여러 보관함** | 회사와 개인 보관함을 함께 열고 사이드바에서 전환합니다. |
| **메모 안의 표** | 행과 열을 끌어 순서를 바꿉니다. 셀을 병합하고 글자 정렬, 배경색, 테두리 색상과 두께를 지정합니다. |
| **Claude 아티팩트** | 아티팩트를 보관함에 저장합니다. Folio가 이를 인식해 `claude` 배지로 표시합니다. |
| **MCP 서버** | Claude Code, Codex, Cursor 등의 에이전트가 25개 도구로 메모를 다룰 수 있습니다. |
| [**파일 형식 검색**](../../Docs/Images/file-types.png) | `⌘P`를 누른 뒤 `.`을 입력하면 지원하는 확장자가 모두 표시됩니다. `.xlsx`를 입력하면 통합 문서만 찾을 수 있습니다. |

## Claude 아티팩트와 HTML 페이지

![전체 페이지로 연 HTML 아티팩트와 메모 목록의 claude 배지](../../Docs/Images/artifact.png)

Claude에게 아티팩트를 Folio에 저장해 달라고 하면 보관함에 `.html` 파일로 저장됩니다. Folio는 파일의 메타데이터를 읽어 메모 목록에 주황색 `claude` 배지를 표시하고 아티팩트를 전체 페이지로 엽니다. 메모에서 `[[Sales Dashboard.html]]`로 링크할 수 있습니다.

스크립트와 네트워크 접근은 파일별로 허용하기 전까지 꺼져 있습니다. 직접 복사해 넣은 예전 아티팩트에는 메타데이터가 없어 배지가 표시되지 않을 수 있습니다.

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
- `⇧⌘H`로 이전 버전을 비교하고 복원합니다.

![태그 찾기](../../Docs/Images/tags.png)

## 파일의 소유권은 사용자에게

- Folio는 저장하기 전에 파일을 다시 확인하며, 다른 앱에서 바꾼 내용을 덮어쓰지 않습니다.
- 메모, 검색 색인, 기록은 Mac에 남습니다. Folio에는 계정도 클라우드 서비스도 없습니다.
- 인터페이스는 29개 언어를 지원하며 Mac의 언어를 따릅니다.

## 로드맵

다음 기능을 검토하고 있습니다. 출시 일정은 아직 정해지지 않았습니다.

- **앱 내 AI 에이전트** — Folio에서 에이전트에게 관련 메모 검색이나 수정안 작성 요청하기
- **모바일 앱** — 휴대폰에서 메모 읽고 편집하기
- **Windows 지원** — Windows용 Folio에서 기존 보관함을 열고 메모 편집하기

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
