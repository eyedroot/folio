import FolioCore
import FolioStrings
import Foundation

enum ExampleVault {
  private static var isKorean: Bool { Language.current == "ko" }
  static var home: String { isKorean ? koreanHome : englishHome }
  static var notes: [(String, String)] { isKorean ? korean : english }
  private static let koreanHome = "여행/교토에서 보낼 사흘.md"
  private static let korean = [
    (
      koreanHome,
      """
      # 교토에서 보낼 사흘

      이번 여행은 천천히 걷기로 했다. ==하루에 한 동네만== 둘러보고, 마음에 드는 곳이 있으면 조금 더 머물기로.

      ## 첫날 · 아라시야마

      이른 아침에 대나무 숲을 걷고 강가에서 커피를 마신다.
      점심은 [[교토 맛집 지도]]에 저장해 둔 소바집에서.

      ## 출발 전 체크리스트

      - [x] 숙소 예약 확인하기
      - [ ] 간사이 공항에서 교토역까지 열차 예매하기
      - [ ] 필름 두 롤과 작은 수첩 챙기기

      ## 여행 일정

      | 날짜 | 동네 | 가 보고 싶은 곳 |
      | --- | --- | --- |
      | 1월 8일 | 아라시야마 | 대나무 숲, 도게츠교 |
      | 1월 9일 | 히가시야마 | 기요미즈데라, 니넨자카 |
      | 1월 10일 | 사쿄구 | 철학의 길, 작은 서점 |
      """
    ),
    ("독서/올해 읽고 싶은 책.md", "# 올해 읽고 싶은 책\n\n한 달에 한 권, 오래 기억할 문장들\n\n- 여행의 이유\n- 작은 것들의 신\n- 자기만의 방"),
    (
      "여행/교토 맛집 지도.md",
      "# 교토 맛집 지도\n\n아라시야마 · 강이 보이는 소바집\n\n오전 11시 전에 도착하기.\n\n[[교토에서 보낼 사흘#여행 일정|전체 일정 보기]]"
    ),
    ("개발/새 노트 앱 아이디어.md", "# 새 노트 앱 아이디어\n\n글을 쓸 때 필요한 것만 남기기\n\n- [x] 빠른 찾기\n- [ ] 여행 노트에 사진 붙이기"),
    ("일상/주말 산책 기록.md", "# 주말 산책 기록\n\n오랜만에 카메라를 들고 한강으로. 햇빛이 낮아지는 시간에 강물 색이 바뀌는 걸 기다렸다."),
    ("일상/12월 회고.md", "# 12월 회고\n\n계속하고 싶은 작은 습관들\n\n> 아침에 세 줄씩 적기."),
    (
      "개발/Swift 편집기 실험.md",
      "# Swift 편집기 실험\n\nTextKit 2와 한글 조합 테스트\n\n```swift\nlet title = \"안녕, Folio\"\n```"
    ),
    ("여행/제주 동쪽 드라이브.md", "# 제주 동쪽 드라이브\n\n세화에서 종달리까지 해안도로를 따라 달린 날."),
    ("독서/문장 수집.md", "# 문장 수집\n\n다시 읽고 싶은 문장들을 모았다.\n\n[[올해 읽고 싶은 책]]"),
  ]

  private static let englishHome = "Travel/Three Days in Kyoto.md"
  private static let english = [
    (
      englishHome,
      """
      # Three Days in Kyoto

      A slow trip on foot. ==One neighborhood a day==, with time to stay where we like it.

      ## Day One · Arashiyama

      Walk the bamboo grove early, then have coffee by the river.
      Lunch at the soba place saved in [[Kyoto Food Map]].

      ## Before Leaving

      - [x] Check the hotel booking
      - [ ] Book the train from Kansai Airport to Kyoto Station
      - [ ] Pack two rolls of film and a small notebook

      ## Schedule

      | Date | Area | Places |
      | --- | --- | --- |
      | January 8 | Arashiyama | Bamboo grove, Togetsukyo Bridge |
      | January 9 | Higashiyama | Kiyomizu-dera, Ninenzaka |
      | January 10 | Sakyo | Philosopher’s Path, small bookshops |

      #travel #kyoto
      """
    ),
    (
      "Reading/Books for This Year.md",
      "# Books for This Year\n\nOne book a month, and the lines worth keeping.\n\n- A Room of One’s Own\n- The God of Small Things\n\n#reading"
    ),
    (
      "Travel/Kyoto Food Map.md",
      "# Kyoto Food Map\n\nArashiyama · Soba with a view of the river\n\nArrive before 11.\n\n[[Three Days in Kyoto#Schedule|See the schedule]]\n\n#travel #food"
    ),
    (
      "Projects/Ideas for a Notes App.md",
      "# Ideas for a Notes App\n\nKeep only what helps writing.\n\n- [x] Quick search\n- [ ] Photos in travel notes"
    ),
    (
      "Projects/Swift Editor Test.md",
      "# Swift Editor Test\n\n```swift\nlet title = \"Hello, Folio\"\n```"
    ),
    (
      "Daily/Weekend Walk.md",
      "# Weekend Walk\n\nOut with the camera, waiting for the river to change color."
    ),
  ]

  static func prepare(in support: URL) throws -> (URL, Bool) {
    let directory = support.appending(
      path: isKorean ? "Folio 예제" : "Folio Examples", directoryHint: .isDirectory)
    let manager = FileManager.default
    if manager.fileExists(atPath: directory.path) { return (directory, false) }
    try manager.createDirectory(
      at: support, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let scratch = support.appending(path: "Examples-" + UUID().uuidString)
    try manager.createDirectory(at: scratch, withIntermediateDirectories: false)
    defer { try? manager.removeItem(at: scratch) }
    let vault = try Vault(root: scratch)
    for folder in Set(notes.map { ($0.0 as NSString).deletingLastPathComponent }) {
      try vault.createFolder(folder)
    }
    for (i, note) in notes.enumerated() {
      _ = try vault.create(note.0, text: note.1 + "\n")
      let seconds = i < 4 ? i * 60 : (i - 3) * 86400
      try manager.setAttributes(
        [.modificationDate: Date().addingTimeInterval(-Double(seconds))],
        ofItemAtPath: scratch.appending(path: note.0).path)
    }
    try manager.moveItem(at: scratch, to: directory)
    return (directory, true)
  }
}

extension Workspace {
  func openExample() async {
    do {
      let (url, created) = try await Task.detached { [support] in
        try ExampleVault.prepare(in: support)
      }.value
      await connect(url, preferred: created ? ExampleVault.home : nil)
      if created && vault?.root.lastPathComponent == url.lastPathComponent {
        togglePin(ExampleVault.home, announces: false)
        togglePin(ExampleVault.notes[1].0, announces: false)
      }
    } catch { notice = message(for: error) }
  }
}
