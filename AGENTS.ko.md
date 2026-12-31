# Folio 코딩 에이전트 안내서

이 문서는 [AGENTS.md](AGENTS.md)의 한국어 번역본이다. 원본은 영문이며, 내용을 바꿀 때는 영문을 먼저 고치고 같은 변경에서 번역본도 맞춘다.

## 제품 목표

Folio는 일상에서 Obsidian을 대신할 macOS 네이티브 노트 앱이다. 빠르고 메모리를 적게 쓰며 메모, 스프레드시트, 도표를 한곳에서 다룬다.

선택이 갈리면 아래 순서로 판단한다.

1. **사용자 파일의 안전.** 내용을 잃거나 알리지 않고 고쳐 쓰지 않는다.
2. **Markdown 우선.** 메모는 Obsidian과 다른 편집기에서도 열리는 UTF-8 `.md` 파일이다. 모든 기능은 Markdown이나 표준 파일 형식으로 읽을 수 있어야 한다.
3. **속도와 메모리.** 입력을 느리게 하거나 유휴 메모리를 늘리는 기능은 완성된 것이 아니다.
4. **네이티브 디자인.** macOS 26의 Apple 메모를 기준으로 삼는다.

사용자가 요청하지 않는 한 자체 클라우드, Apple 메모 데이터베이스 동기화, Obsidian 플러그인 실행, Canvas와 Bases 편집은 범위에서 제외한다.

## 명령

| 작업 | 명령 |
| --- | --- |
| Debug 빌드와 전체 테스트 | `make test` |
| 테스트 묶음 1개 실행 | `swift test --filter SheetGridTests` |
| 빠른 테스트와 이 브랜치에서 바뀐 느린 테스트 | `make check` |
| 서식(strict), 스크립트와 plist 검사 | `make lint` |
| 서식 적용 | `xcrun swift-format format -i <파일>` |
| 스크립트 테스트 | `python3 -B -m unittest discover -s Tests/Scripts` |
| Release 앱 생성(`dist/release/Folio.app`) | `make build` |
| Release 앱 생성과 CLI·MCP 점검 | `make smoke` |
| 노트 10,000개 검색·색인 성능 측정 | `make benchmark` |

빌드 병렬 수는 `JOBS=4`처럼 지정한다. macOS 15 이상, Swift 6.2 이상과 Xcode가 필요하다. macOS 27 SDK의 AppKit 타입은 `#available` 안에서 사용한다.

테스트에서 선택적으로 쓰는 환경 변수는 다음과 같다.

- `FOLIO_SNAPSHOTS=<폴더>`: 테스트가 그린 창을 PNG로 저장한다.
- `FOLIO_XLSX_SAMPLES=<폴더>`: 다른 앱에서 저장한 파일로 통합 문서 호환성을 시험한다.
- `FOLIO_TEST_CLI=<경로>`: 번들에 포함된 `folio` 실행 파일을 지정한다.
- `FOLIO_BENCHMARK=<개수>`: 성능 테스트를 켠다.

## 모듈

| 모듈 | 역할 |
| --- | --- |
| `FolioStrings` | 화면 문구. `L(…)`, 언어 설정과 언어별 `.strings` 파일 |
| `FolioCore` | 파일 조율과 편집 잠금, SQLite 색인, Markdown 해석, 링크, 수정 기록, 텍스트 비교 |
| `FolioSheets` | 셀과 서식 모델, 수식 계산, XLSX 읽기와 쓰기 |
| `FolioEditor` | `NSTextView` 편집기, 입력 조합, 명령 메뉴, Markdown 편집 명령 |
| `FolioApp` | SwiftUI 창, 작업 상태, 단축키, 스프레드시트 그리드, Mermaid 작업 프로세스 |
| `FolioPanels`, `FolioPicker` | 별도 프로세스에서 파일 선택 |
| `FolioAgent`, `FolioCLI` | MCP 서버, 명령줄 도구, 에이전트 등록 |

`FolioCore`와 `FolioSheets`는 AppKit이나 SwiftUI를 가져오지 않는다. 파일과 해석 규칙을 이곳에 두어 창 없이 시험할 수 있게 한다.

## 파일 안전

- 파일은 `Vault`를 거쳐 쓴다. `Vault`는 앞서 읽은 버전과 디스크의 파일을 비교하고, 외부에서 바뀌었으면 덮어쓰지 않는다. 보관함에 `FileManager`나 `Data.write`로 직접 쓰지 않는다.
- 저장하기 전에 이전 내용을 `NoteHistory`에 남긴다. 자기가 쓴 내용을 이어서 저장하는 편집기만 `continuing`을 넘길 수 있고, 이때 정해 둔 간격 안의 저장은 기록에서 빠진다. 이전 버전 복원, 에이전트의 수정, 다른 앱의 수정, 많은 내용의 삭제는 항상 기록한다.
- 사용자가 고치지 않은 바이트를 보존한다. 줄바꿈 방식, YAML 머리말, 콜아웃 대소문자, 주석, 해석하지 못한 문법이 해당한다.
- 새 파일 이름은 NFC로 만든다. macOS와 iCloud가 NFD를 돌려줄 수 있으므로 경로를 비교할 때 유니코드 정규화를 고려한다.
- `Vault`를 통해 관리하는 Folio 전용 `.folio/settings-<UUID>.json` 외에는 `.obsidian`과 숨김 파일을 건드리지 않는다.
- `.xlsx`는 실제 Open XML 통합 문서여야 한다. CSV를 이 확장자로 저장하지 않는다. 공유 수식이나 배열 수식처럼 안전하게 고칠 수 없는 부분이 있으면 편집을 거부하고 원본을 지킨다.
- 보관함 밖의 Folio 데이터는 `~/Library/Application Support/Folio/`의 `Index`, `Recovery`, `History`에 있다.

## 메모리와 속도

노트 10,000개 보관함과 Release 빌드로 잰 목표는 다음과 같다.

- 유휴 상태에서 주 프로세스, 보조 프로세스, WebKit 프로세스를 합쳐 120MiB 이하. HTML 페이지를 연 상태는 따로 측정한다.
- 노트 전환 50ms 이내(p95)
- 문서를 계속 전환해도 메모리가 일정 수준에서 멈춤. 열어 본 문서 수에 비례해 늘지 않아야 한다.

측정에서 드러난 문제로 정한 규칙은 다음과 같다.

- **긴 목록.** 노트 목록을 `LazyVStack`과 `scrollTo`로 만들지 않는다. 지나간 행을 모두 보관해 큰 보관함에서 약 300MiB를 더 썼다. `NoteList`는 화면 근처의 행만 만든다.
- **큰 캔버스.** 문서 전체 크기의 뷰에 그리지 않는다. `SheetGridCanvas`는 화면에 보이는 크기를 유지한다.
- **스프레드시트 셀.** 보이는 셀만 AppKit으로 그린다. 셀마다 SwiftUI 뷰를 만들지 않는다.
- **텍스트 뷰.** `NSTextView`를 가진 `NSViewRepresentable`은 `dismantleNSView`에서 `releaseTextSystem()`을 호출한다. 호출하지 않으면 AppKit이 텍스트 컨테이너를 누수하고, macOS 27에서는 선택 관리자도 누수한다.
- **WebKit.** 주 프로세스는 HTML 페이지를 현재 문서로 열었을 때만 `WKWebView`를 만든다(`WebPageController`). 임베드는 카드로 표시한다. Mermaid는 별도 작업 프로세스에서 실행하고 유휴 상태가 되면 끝난다. 비용을 측정하고 합의하기 전에는 다른 용도로 추가하지 않는다.
- **무거운 작업.** 해석, 비교, 색인, 디코딩은 메인 액터 밖에서 처리하고 결과를 반영하기 전에 취소 여부를 확인한다.

목록, 편집기, 그리드, 캐시를 바꾼 뒤에는 메모리를 점검한다.

1. `swift test --filter MemoryLifetimeTests`를 실행한다. 문서를 반복해서 전환하며 닫은 문서가 해제되는지, 메모리가 일정해지는지 확인한다.
2. 목록이나 캔버스를 바꿨다면 큰 합성 보관함과 Release 빌드로 측정한다. `Scripts/memory_fixture.py`로 보관함을 만들고 `Scripts/measure_memory.py <pid> --seconds 60 --idle-after 30`으로 관련 프로세스를 함께 잰다.
3. 활성 상태와 유휴 상태, WebKit과 나머지 프로세스를 나눠 보고한다.

메모리가 늘면 두 시점의 `heap -s <pid>`를 비교하고 `leaks --trace=<주소> <pid>`로 참조 경로를 따라간다. AppKit은 이벤트가 들어올 때만 autorelease pool을 비우므로 이벤트가 없는 테스트에서는 누수처럼 보일 수 있다.

## HTML 페이지

- 보관함의 HTML 파일은 신뢰하지 않는다. 사용자가 파일별로 허용하기 전에는 스크립트와 외부 연결을 막는다. 차단 규칙을 적용할 수 없으면 페이지를 불러오지 않는다.
- 링크가 현재 페이지를 바꾸지 않게 한다. 보관함 파일은 Folio에서, 웹 주소는 브라우저에서 연다. 스크립트가 클릭을 흉내 낼 수 있으므로 스크립트를 허용한 페이지에서는 먼저 확인한다.
- `WebPageTests`는 로컬 서버로 들어온 실제 연결 수를 센다. 외부 연결을 허용하는 경우도 유지한다. 연결 수 집계가 동작한다는 근거다.

## 보호할 편집 동작

- **한글 조합.** `hasMarkedText()`가 참인 동안 텍스트를 바꾸거나 선택 영역을 옮기거나 서식을 다시 입히지 않는다. 확정된 글자뿐 아니라 조합 중인 글자로도 시험한다.
- **세 가지 모드.** 읽기, 위지윅, Markdown 원문은 같은 파일을 보여 준다. 편집 명령은 두 편집 모드에서 모두 동작하거나 사용할 수 없음을 분명히 표시해야 한다.
- **실행 취소.** 사용자 동작 1회가 실행 취소 1단계다. 포커스는 입력하던 곳에 남는다.
- **단축키.** `FolioAction`에 동작과 기본 키를 추가하면 메뉴, 키 입력 처리, 설정 목록에 함께 반영된다. 시스템 단축키와 겹치는지 확인한다.
- **명령 메뉴.** 코드, URL, 경로에서는 열리지 않는다.

## 화면

- UI 설계, 구현, 검토 등 모든 UI 작업을 시작하기 전에 반드시 [DESIGN.md](DESIGN.md)를 읽고 디자인 및 검증 기준을 따른다.
- 밝은 화면과 어두운 화면, 2열과 3열, 폭 840pt 창을 지원한다.
- 강조색은 `Preferences.tint`, 문서 글꼴은 `Preferences.typography`, 인터페이스 글꼴은 `interfaceFont(_:weight:)`, 구분선은 시스템 색을 쓴다.
- 읽기와 위지윅은 같은 뷰(`NoteText`, `TextBlockRow`와 블록 뷰)로 그려 모양이 같다. `InteractionTests`가 그려진 화면을 비교한다.
- 작은 조작 요소는 `hitTarget(_:)`로 클릭 영역을 넓힌다. 열 경계는 양쪽에서 끌 수 있어야 한다.
- 화면 문구는 영어로 `L("…")`에 쓰고 `Sources/FolioStrings/Languages`의 모든 파일에 추가한다. `python3 Scripts/strings.py`가 빠진 키를 보여 주며 `make lint`에서도 실행된다. 언어마다 어순이 다르므로 문자열을 이어 붙이지 않고 값은 `\(value)`로 넣는다. `Notes: \(count)`처럼 복수형을 피한다. 언어별 용어는 macOS가 쓰는 말을 따른다. 번역된 문구를 설정값으로 저장하지 않는다. 날짜와 숫자에는 `Language.locale`을 쓴다.
- 아이콘만 있는 버튼에는 도움말과 접근성 이름을 넣는다.
- 화면 작업은 렌더링한 결과를 확인한 뒤 완료로 본다. 빌드 성공만으로는 화면이 그려진다고 볼 수 없다.

## 테스트

- 사용자나 호출자가 의존하는 동작을 시험한다. 해당 동작을 없애면 테스트가 실패해야 한다.
- `FolioCoreTests`, `FolioSheetsTests`, `FolioEditorTests`, `FolioAgentTests`가 각 모듈을 맡는다. `FolioAppTests`는 실제 창을 그리므로 로그인된 그래픽 세션이 필요하다.
- 테스트 창은 `orderBackOnBuiltInDisplay()`로 연다. 사용 중인 외부 모니터에 창이 뜨지 않게 하기 위해서다.
- 테스트는 임시 폴더와 별도 `UserDefaults` 도메인을 쓴다. 테스트, 성능 측정, 수동 확인에 사용자의 보관함이나 iCloud 원본을 쓰지 않는다.
- 수동으로 확인할 때는 앱을 복사해 다른 번들 식별자를 지정한다. 설치된 앱의 설정과 색인을 건드리지 않기 위해서다. 직접 실행한 프로세스만 종료한다.

## 코드 작성

- 서식은 `swift-format` strict 모드를 따른다. Swift 6 언어 모드를 쓰므로 동시성 오류는 `nonisolated(unsafe)` 대신 격리를 바로잡아 해결한다.
- 기존 구조에 맞는 가장 단순한 변경을 고른다. 새 계층, 관련 없는 리팩터링, 새 의존성은 피한다.
- 주석에는 플랫폼 결함, 불변 조건, 측정된 한계처럼 코드로 드러나지 않는 이유만 적는다. 주석과 문서에 줄 번호를 쓰지 않는다.
- 의존성을 추가하면 `Package.swift`에 버전을 고정하고 `Scripts/bundle.sh`에 라이선스를 넣는다.

## 변경 마무리

1. 작업 중에는 변경과 관련된 테스트만 실행하고, 끝나면 `make lint`를 실행한다. 고칠 때마다 전체 테스트를 반복하지 않는다.
   - 같은 브랜치에서 다음 기능을 시작하기 전에 `make check`를 실행한다. 기능이 하나뿐이면 건너뛴다. 고치지는 않았지만 변경과 관련된 느린 테스트는 이름을 지정한다. 예: `make check TESTS='Toolbar|Sidebar'`
   - `make test`는 PR을 올리기 전과 릴리스 전에 1회 실행한다. 실패하면 고친 뒤 실패한 테스트와 고친 부분의 테스트를 다시 실행한다. 고친 범위가 그보다 넓을 때만 전체를 반복한다.
   - 테스트가 도는 동안 같은 폴더의 소스를 고치지 않는다. 어느 단계를 어떤 코드 상태에서 실행했는지 밝힌다.
2. CLI, MCP 서버, 번들, 파일 처리를 바꿨다면 `make smoke`를 실행한다.
3. 사용자에게 보이는 동작이 바뀌면 `Docs/Guide.md`와 `Docs/Guide.ko.md`를 함께 고친다. `README.md`는 `Docs/README`에 있는 번역 28개의 원문이므로, 바꾸면 번역도 모두 고친다. README의 그림은 `ReadmeScreenshotTests`와 `Scripts/readme_images.py`로 만든다. 측정값은 `Docs/Verification.md`에 남긴다.
4. 빌드한 것, 통과한 테스트, 실행 중인 앱에서 확인한 것, 확인하지 못한 것을 나눠 보고한다.
5. 커밋과 푸시는 사용자가 요청할 때만 한다.
