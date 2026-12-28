# CLI와 MCP

## 앱에서 등록

1. Folio에서 에이전트에 연결할 보관함을 연다.
2. ⌘, → 에이전트 연결에서 접근할 폴더와 권한을 정한다. 보관함 전체 또는 최상위 폴더 1개를 고른다. 처음에는 보관함 전체, 읽기 전용이다.
3. 에이전트 목록에서 ‘연결…’을 누르고 폴더와 권한을 확인한다. Folio는 서버가 응답하는지 확인한 뒤 등록한다.
4. 에이전트를 다시 시작한다.

Codex와 Claude Code는 설치된 공식 CLI로 등록한다. Cursor, Antigravity, Grok, OpenCode는 사용자 설정 파일에 등록한다. 설정 파일에 주석이 있거나 형식이 다르면 바꾸지 않고 ‘직접 설정’에 붙여 넣을 내용을 보여 준다. Grok과 OpenCode는 공개 문서의 형식에 맞춰 구현했으며 실제 도구에서의 연결은 확인하지 않았다.

목록에는 에이전트별 연결 상태와 등록된 폴더, 권한이 표시된다. 폴더나 권한을 바꾸면 ‘설정 다름’으로 표시되며 ‘변경 적용…’을 눌러 등록을 바꾼다. 앱을 옮긴 경우에도 같은 방법으로 실행 경로를 바꾼다. 제거할 때는 ‘해제…’를 누른다. 직접 등록한 `folio` 서버는 덮어쓰거나 지우지 않는다.

‘MCP 서버와 도구’의 ‘점검’은 앱에 포함된 서버를 실행해 버전, 도구 수, 응답 시간을 보여 준다. ‘직접 설정’에서는 Claude Code와 Codex의 등록 명령, 다른 앱에 쓸 JSON을 복사할 수 있다.

허용 폴더의 하위 폴더도 대상이다. 외부 서비스를 쓰는 에이전트는 검색 결과나 원문을 해당 서비스에 전달할 수 있다. 필요한 폴더만 선택한다. 등록 상태와 에이전트 내부에서의 연결 성공은 구분한다.

## 명령 실행

프로젝트 루트에서 실행한다. 별도 설치 없이 앱 번들의 CLI를 사용할 수 있다. 아래 예시는 임시 보관함만 사용한다.

```sh
FOLIO="$PWD/dist/release/Folio.app/Contents/Helpers/folio"
VAULT="$(mktemp -d)"
printf '# 교토\n\n기차표 예약\n' | "$FOLIO" --vault "$VAULT" --allow-write create '교토.md' --stdin
"$FOLIO" --vault "$VAULT" list
"$FOLIO" --vault "$VAULT" search '기차표'
"$FOLIO" --vault "$VAULT" read '교토.md'
"$FOLIO" --vault "$VAULT" links '교토.md'
```

보관함은 절대 경로, 메모는 보관함 기준 상대 경로로 지정한다. 성공 결과는 JSON으로 표준 출력에 기록한다. CLI 오류는 표준 오류에 JSON을 출력하고 종료 코드 1을 반환한다. `list`는 한 번에 100개까지 반환하며 다음 요청은 `--offset` 값에 `nextPage`를 넣는다.

## 부분 수정

```sh
VERSION="$("$FOLIO" --vault "$VAULT" read '교토.md' | plutil -extract version raw -)"
PATCH='{"old":"기차표 예약","new":"기차표 예약 완료"}'
printf '%s' "$PATCH" | "$FOLIO" --vault "$VAULT" --allow-write patch '교토.md' --if-version "$VERSION" --stdin --dry-run
printf '%s' "$PATCH" | "$FOLIO" --vault "$VAULT" --allow-write patch '교토.md' --if-version "$VERSION" --stdin --apply
```

기본값은 미리보기다. 수정할 문자열이 1곳에서만 일치해야 한다. 중복 일치, 편집 잠금, 버전 불일치가 발생하면 최신 원문과 변경 의도를 확인한다.

## 표준 입출력 서버

```sh
"$FOLIO" --vault "$VAULT" mcp
```

MCP 클라이언트에는 `command`로 실행 파일의 절대 경로, `args`로 `["--vault", "/absolute/path/to/notes", "mcp"]`를 지정한다. 쓰기를 허용할 때만 `mcp` 앞에 `--allow-write`를 추가한다.

| 읽기 도구 | 역할 |
| --- | --- |
| get_overview | 폴더, 태그, 최근 메모 요약 |
| list_notes, search_notes | 메모 목록과 검색. 폴더, 태그, 수정일 등으로 거른다 |
| read_note, read_notes | 메모 하나 또는 여러 개 읽기. 제목 아래만 읽을 수도 있다 |
| get_outline | 제목 구조 |
| get_links, check_links | 연결된 메모와 백링크, 끊어진 링크 |
| list_tags, list_tasks | 태그와 할 일 |
| list_revisions, read_revision | 수정 기록 목록과 이전 버전 |
| read_workbook | 스프레드시트 셀 |

| 쓰기 도구 | 역할 |
| --- | --- |
| create_note, create_folder | 새 메모와 폴더. 기존 파일은 덮어쓰지 않는다. 메모를 만들 때 생성일과 수정일을 지정할 수 있다 |
| append_to_note, patch_note, replace_section | 내용 추가, 한 부분 바꾸기, 제목 아래 바꾸기 |
| set_properties, set_task | 메모 속성과 할 일 완료 표시 |
| set_dates | 메모 파일의 생성일과 수정일. 내용과 속성은 바꾸지 않는다 |
| restore_revision | 이전 버전으로 복원 |
| save_artifact | 아티팩트나 HTML 페이지를 보관함에 저장 |
| create_workbook, update_cells | 스프레드시트 만들기와 셀 바꾸기 |

각 도구의 입력 형식은 `"$FOLIO" --vault "$VAULT" tools`로 확인한다. 같은 도구를 CLI에서도 실행할 수 있다.

```sh
printf '{"query":"기차표"}' | "$FOLIO" --vault "$VAULT" call search_notes --stdin
```

쓰기 권한이 없으면 쓰기 도구를 노출하지 않는다. 읽기 전용이어도 이 Mac에 보관된 수정 기록은 읽을 수 있다. patch_note의 dryRun은 기본 true이고 false를 명시해야 저장한다. 버전을 받는 도구는 그사이 바뀐 메모를 고치지 않는다. 고치기 전 내용은 항상 수정 기록에 남는다. 날짜만 바꾸는 set_dates는 수정 기록을 남기지 않고 이전 날짜를 결과로 돌려준다. 이후에 메모를 고치면 수정일이 현재 시각으로 바뀌므로 마지막에 호출한다. 삭제, 파일 이동, 셸 실행 기능은 제공하지 않는다.

### 아티팩트 저장

Claude Code에서 만든 아티팩트를 “이 아티팩트를 Folio에 저장해 줘”처럼 요청해 보관함에 `.html` 파일로 저장할 수 있다. 메모 목록에는 주황색 `claude` 배지가 붙고 전체 페이지로 열린다. 같은 이름의 파일은 덮어쓰지 않으므로 새 버전은 다른 이름으로 저장한다.

배지는 파일의 메타데이터로만 판단한다. Claude가 게시용 페이지에 넣는 `<meta name="claude:…">` 또는 Folio가 저장할 때 기록하는 `<meta name="folio:source" content="claude…">`가 있으면 표시한다. 메타데이터가 없는 예전 아티팩트를 직접 복사해 넣으면 배지가 나오지 않는다. 스크립트와 외부 연결은 기본으로 꺼져 있으며, 필요한 아티팩트는 문서 아래쪽에서 파일별로 허용한다.

도구 외에 다음을 제공한다.

- 리소스: 메모를 `folio://note/{경로}`로 읽는다. 경로 자동 완성을 지원한다.
- 프롬프트: ask_notes, summarize_note, weekly_review, plan_tasks, tidy_links.

## 구현 참고 자료

- [MCP 초기화와 버전 협상](https://modelcontextprotocol.io/specification/2025-11-25/basic/lifecycle), [도구 스키마와 응답 형식](https://modelcontextprotocol.io/specification/2025-11-25/server/tools)
- [Codex MCP 등록](https://developers.openai.com/codex/mcp/), [Claude Code MCP 설정](https://code.claude.com/docs/en/mcp), [Cursor MCP 설정](https://cursor.com/docs/context/mcp)
- [Antigravity MCP 설정](https://codelabs.developers.google.com/developer-knowledge-mcp-antigravity), [Grok Build](https://github.com/xai-org/grok-build), [OpenCode MCP 설정](https://opencode.ai/docs/mcp-servers)
