<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Biểu tượng Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Ghi chú, bảng tính và trang web trong một thư mục gồm các tệp thông thường.<br>Ứng dụng gốc cho macOS, ưu tiên Markdown.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · Tiếng Việt · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Một ghi chú trong Folio có hình ảnh, khung chú thích và checklist](../../Docs/Images/notes.png)

Folio mở một thư mục trên máy Mac của bạn dưới dạng kho. Ghi chú là tệp Markdown, bảng tính là tệp Excel và trang là tệp HTML, nên mọi ứng dụng khác vẫn đọc được. Một kho Obsidian có sẵn hoặc thư mục iCloud Drive dùng được nguyên trạng.

## Điểm nổi bật

| | |
| --- | --- |
| **Ghi chú Markdown** | Soạn trực quan hoặc trong mã nguồn. Cả hai đều đọc và ghi cùng một tệp `.md`. |
| **Bảng tính Excel** | Tạo và chỉnh sửa sổ làm việc `.xlsx` thực sự với công thức và định dạng. |
| **Trang HTML** | Mở tệp `.html` thành trang đầy đủ bên cạnh ghi chú của bạn. |
| **Artifact của Claude** | Lưu artifact vào kho. Folio nhận ra chúng và đánh dấu bằng huy hiệu `claude`. |
| **Máy chủ MCP** | Cho phép Claude Code, Codex, Cursor và các tác nhân khác làm việc với ghi chú của bạn qua 24 công cụ. |
| **Nhanh và nhẹ** | Khoảng 90 MiB bộ nhớ khi nghỉ, đo trên bản dựng Release. |

## Artifact của Claude và trang HTML

![Một artifact HTML được mở thành trang đầy đủ, với huy hiệu claude trong danh sách ghi chú](../../Docs/Images/artifact.png)

Hãy yêu cầu Claude lưu một artifact vào Folio, artifact đó sẽ trở thành tệp `.html` trong kho của bạn. Folio đọc siêu dữ liệu trong tệp, hiển thị huy hiệu `claude` màu cam trong danh sách ghi chú và mở artifact thành trang đầy đủ. Bạn có thể liên kết đến nó từ một ghi chú bằng `[[Sales Dashboard.html]]`.

Tập lệnh và quyền truy cập mạng bị tắt cho đến khi bạn cho phép đối với từng tệp. Artifact cũ do bạn tự sao chép vào có thể không có siêu dữ liệu và do đó không có huy hiệu.

## Bảng tính Excel

![Một sổ làm việc ngân sách có công thức](../../Docs/Images/spreadsheet.png)

Nhấn `⇧⌘N` để tạo sổ làm việc. Đó là tệp Excel thực sự, cũng mở được trong Numbers. Folio tính các công thức thông dụng như `SUM`, `AVERAGE` và `IF`. Nếu sổ làm việc có phần không thể chỉnh sửa an toàn, Folio giữ nguyên bản gốc.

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
- `⌘H` so sánh và khôi phục các phiên bản trước.

![Tìm một thẻ](../../Docs/Images/tags.png)

## Tệp của bạn vẫn là của bạn

- Folio kiểm tra lại tệp trước khi lưu và không ghi đè lên thay đổi từ ứng dụng khác.
- Ghi chú, chỉ mục tìm kiếm và lịch sử nằm trên máy Mac của bạn. Folio không có tài khoản và không có dịch vụ đám mây.
- Giao diện có 29 ngôn ngữ và theo ngôn ngữ của máy Mac.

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
