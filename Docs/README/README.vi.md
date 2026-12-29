<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Biểu tượng Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Viết ghi chú Markdown và chỉnh sửa sổ làm việc Excel (<code>.xlsx</code>) trong một ứng dụng macOS gốc.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Tải Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.11">v0.1.11</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · Tiếng Việt · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Một ghi chú trong Folio có hình ảnh, khung chú thích và checklist](../../Docs/Images/notes.png)

Mở một thư mục trên máy Mac làm kho Folio. Các tệp vẫn ở nguyên vị trí, kể cả ghi chú trong kho Obsidian hoặc iCloud Drive.

## Sổ làm việc Excel (`.xlsx`)

Trong menu hình bút chì, hãy chọn ghi chú Markdown hoặc sổ làm việc Excel. Nhấn `⇧⌘N` để tạo sổ làm việc hoặc mở tệp `.xlsx` từ cùng danh sách với ghi chú. Trong bảng ngân sách quý này, ô `E8` cộng sáu mục bằng `=SUM(E2:E7)`. Khi thay đổi chi phí, tổng và tỷ lệ phần trăm sẽ cập nhật.

![Q4 Budget.xlsx trong Folio với công thức của E8 và tổng đã tính](../../Docs/Images/spreadsheet.png)

[Tải sổ làm việc mẫu (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.11/Q4-Budget.xlsx)

Trong sổ làm việc tạo bằng Folio, bạn có thể thêm trang tính, đổi độ rộng cột, định dạng ô và tính các công thức như `SUM`, `AVERAGE` và `IF`. Các tệp cũng mở được trong Excel và Numbers. Chọn một vùng ô rồi nhấn `⌘1` để định dạng hoặc chọn Chèn → Biểu đồ để tạo biểu đồ.

Với sổ làm việc do ứng dụng khác lưu, Folio giữ định dạng gốc trong tệp và chỉ cho phép sửa giá trị ô. Folio chặn lưu không an toàn, bao gồm thay đổi sổ có công thức dùng chung hoặc công thức mảng.

## Tệp được hỗ trợ

| Định dạng | Phần mở rộng | Trong Folio |
| --- | --- | --- |
| Markdown | `.md` | Đọc và sửa ghi chú trực quan hoặc dưới dạng mã nguồn Markdown. |
| Excel | `.xlsx` | Tạo và sửa sổ làm việc có công thức và định dạng. |
| HTML | `.html`, `.htm` | Xem trang. Tập lệnh và truy cập mạng mặc định bị tắt. |
| PDF | `.pdf` | Đọc, tìm kiếm, thu phóng và mở liên kết đến trang như `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Đọc với tô sáng cú pháp và số dòng; chuyển giữa chế độ mã nguồn và thụt lề. |
| CSV | `.csv` | Xem hàng và cột. Công thức được giữ dưới dạng văn bản. |
| Excel 97–2003 | `.xls` | Xem trước sổ làm việc bằng Quick Look của macOS. |

Ghi chú Markdown mở trong Folio. Trong [**Cài đặt → Mở tệp**](../../Docs/Images/file-opening.png), chọn Folio hoặc ứng dụng mặc định của Mac cho 6 loại tệp còn lại (HTML gồm .html và .htm). Chỉ Markdown và XLSX hỗ trợ chỉnh sửa. Bấm chuột phải vào tệp để dùng ứng dụng khác một lần.

## Điểm nổi bật

| | |
| --- | --- |
| **Nhiều kho** | Mở cùng lúc thư mục công việc và cá nhân, rồi chuyển giữa chúng trong thanh bên. |
| **Bảng trong ghi chú** | Kéo để sắp xếp lại hàng và cột. Gộp ô, căn chỉnh văn bản và điều chỉnh màu nền, màu và độ rộng đường viền. |
| **Artifact của Claude** | Lưu artifact vào kho. Folio nhận ra chúng và đánh dấu bằng huy hiệu `claude`. |
| **Máy chủ MCP** | Cho phép Claude Code, Codex, Cursor và các tác nhân khác làm việc với ghi chú của bạn qua 25 công cụ. |
| [**Tìm theo loại tệp**](../../Docs/Images/file-types.png) | Nhấn `⌘P` và nhập `.` để xem tất cả phần mở rộng được hỗ trợ. Nhập `.xlsx` để tìm sổ làm việc. |

## Artifact của Claude và trang HTML

![Một artifact HTML được mở thành trang đầy đủ, với huy hiệu claude trong danh sách ghi chú](../../Docs/Images/artifact.png)

Hãy yêu cầu Claude lưu một artifact vào Folio, artifact đó sẽ trở thành tệp `.html` trong kho của bạn. Folio đọc siêu dữ liệu trong tệp, hiển thị huy hiệu `claude` màu cam trong danh sách ghi chú và mở artifact thành trang đầy đủ. Bạn có thể liên kết đến nó từ một ghi chú bằng `[[Sales Dashboard.html]]`.

Tập lệnh và quyền truy cập mạng bị tắt cho đến khi bạn cho phép đối với từng tệp. Artifact cũ do bạn tự sao chép vào có thể không có siêu dữ liệu và do đó không có huy hiệu.

## Tác nhân và MCP

![Kết nối tác nhân trong Cài đặt](../../Docs/Images/mcp.png)

Folio có sẵn một máy chủ MCP và một công cụ dòng lệnh. Kết nối Claude Code, Codex, Cursor, Antigravity, Grok hoặc OpenCode trong Cài đặt, rồi chọn thư mục và việc tác nhân có được ghi hay không.

- Tìm ghi chú, đọc một mục, đi theo liên kết và liệt kê thẻ hoặc công việc.
- Thay đổi một mục, một checklist hoặc các ô bảng tính. Có thể xem trước các thay đổi đối với văn bản hiện có.
- Lưu artifact, tạo ghi chú và sổ làm việc.
- Văn bản trước mỗi lần thay đổi ghi chú được giữ lại trong lịch sử phiên bản.

Xem [hướng dẫn cho tác nhân](../../Docs/Agents.md) (tiếng Hàn).

## Viết và tìm kiếm

![Soạn trực quan với sơ đồ Mermaid ở giao diện tối](../../Docs/Images/dark.png)

- Markdown có hiệu lực ngay khi bạn gõ, và `/` mở menu các khối.
- Khung chú thích, bảng, khối mã và sơ đồ Mermaid hiển thị ngay trong ghi chú.
- `⌘P` tìm ghi chú, `⌘L` tìm thư mục và `⇧⌘F` tìm trong văn bản của kho.
- `#thẻ` dùng để nhóm ghi chú. Gõ `#` đầu tiên trong `⌘P` để tìm thẻ.
- `⇧⌘H` so sánh và khôi phục các phiên bản trước.

![Tìm một thẻ](../../Docs/Images/tags.png)

## Tệp của bạn vẫn là của bạn

- Folio kiểm tra lại tệp trước khi lưu và không ghi đè lên thay đổi từ ứng dụng khác.
- Ghi chú, chỉ mục tìm kiếm và lịch sử nằm trên máy Mac của bạn. Folio không có tài khoản và không có dịch vụ đám mây.
- Giao diện có 29 ngôn ngữ và theo ngôn ngữ của máy Mac.

## Lộ trình

Chúng tôi đang tìm hiểu các ý tưởng sau. Chưa có ngày phát hành.

- **Tác nhân AI trong ứng dụng.** Yêu cầu tác nhân tìm ghi chú liên quan hoặc đề xuất chỉnh sửa ngay trong Folio.
- **Ứng dụng di động.** Đọc và chỉnh sửa ghi chú trên điện thoại.
- **Hỗ trợ Windows.** Mở kho và chỉnh sửa ghi chú trong Folio trên Windows.

## Tải về

[**Tải về Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Giải nén tệp và di chuyển Folio vào thư mục Ứng dụng. Bạn cần macOS 15 trở lên và máy Mac có chip Apple. Ứng dụng đã được Apple công chứng và sẽ báo khi có phiên bản mới.

## Dựng ứng dụng

Bạn cần macOS 15 trở lên, Swift 6.2 trở lên và Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` tạo `dist/release/Folio.app`.

## Thông tin thêm

- [Hướng dẫn](../../Docs/Guide.md) (tiếng Anh): tất cả tính năng, phím tắt và giới hạn
- [Đóng góp](../../AGENTS.md) (tiếng Anh): quy tắc về an toàn tệp và bộ nhớ, và cách kiểm thử
- [Nhật ký kiểm thử](../../Docs/Verification.md) (tiếng Hàn)
