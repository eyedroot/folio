<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ikon Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Tulis nota Markdown dan edit buku kerja Excel (<code>.xlsx</code>) dalam satu aplikasi macOS asli.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Muat turun Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.11">v0.1.11</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · Bahasa Melayu · <a href="README.hi.md">हिन्दी</a></p>

![Nota dalam Folio dengan gambar, petak info dan senarai semak](../../Docs/Images/notes.png)

Buka folder pada Mac sebagai vault Folio. Fail kekal di tempat asal, termasuk nota dalam vault Obsidian atau iCloud Drive.

## Buku kerja Excel (`.xlsx`)

Pilih nota Markdown atau buku kerja Excel daripada menu pensel. Tekan `⇧⌘N` untuk mencipta buku kerja atau buka fail `.xlsx` daripada senarai yang sama dengan nota. Dalam belanjawan suku tahunan ini, sel `E8` menjumlahkan enam kategori dengan `=SUM(E2:E7)`. Ubah perbelanjaan dan jumlah serta peratusan akan dikemas kini.

![Q4 Budget.xlsx dalam Folio dengan formula E8 dan jumlah yang dikira](../../Docs/Images/spreadsheet.png)

[Muat turun buku kerja contoh (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.11/Q4-Budget.xlsx)

Dalam buku kerja yang dicipta dalam Folio, anda boleh menambah helaian, mengubah lebar lajur, memformat sel dan mengira formula seperti `SUM`, `AVERAGE` dan `IF`. Fail juga boleh dibuka dalam Excel dan Numbers. Pilih julat sel dan tekan `⌘1` untuk memformatkannya atau pilih Selit → Carta untuk membuat carta.

Bagi buku kerja yang disimpan oleh aplikasi lain, Folio mengekalkan format asal dalam fail dan mengehadkan suntingan kepada nilai sel. Simpanan yang tidak selamat disekat, termasuk perubahan pada buku kerja dengan formula kongsi atau tatasusunan.

## Fail yang disokong

| Format | Sambungan | Dalam Folio |
| --- | --- | --- |
| Markdown | `.md` | Baca dan edit nota secara visual atau sebagai sumber Markdown. |
| Excel | `.xlsx` | Cipta dan edit buku kerja dengan formula dan pemformatan. |
| HTML | `.html`, `.htm` | Lihat halaman. Skrip dan akses rangkaian dimatikan secara lalai. |
| PDF | `.pdf` | Baca, cari, zum dan ikuti pautan ke halaman seperti `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Baca dengan penyerlahan sintaks dan nombor baris; tukar antara paparan sumber dan berinden. |
| CSV | `.csv` | Lihat baris dan lajur. Formula kekal sebagai teks. |
| Excel 97–2003 | `.xls` | Pratonton buku kerja dengan Quick Look macOS. |

Nota Markdown dibuka dalam Folio. Dalam [**Seting → Pembukaan Fail**](../../Docs/Images/file-opening.png), pilih Folio atau app lalai Mac untuk 6 jenis fail lain (HTML merangkumi .html dan .htm). Hanya Markdown dan XLSX boleh diedit. Klik kanan fail untuk menggunakan app lain sekali sahaja.

## Sorotan

| | |
| --- | --- |
| **Pelbagai vault** | Buka folder kerja dan peribadi bersama dan tukar antaranya di bar sisi. |
| **Jadual dalam nota** | Seret untuk menyusun semula baris dan lajur. Gabungkan sel, jajarkan teks dan laraskan warna isian, warna sempadan serta lebar garisan. |
| **Artifak Claude** | Simpan artifak ke peti besi. Folio mengenalinya dan menandakannya dengan lencana `claude`. |
| **Pelayan MCP** | Benarkan Claude Code, Codex, Cursor dan ejen lain bekerja dengan nota anda melalui 25 alat. |
| [**Cari mengikut jenis fail**](../../Docs/Images/file-types.png) | Tekan `⌘P` dan taip `.` untuk melihat semua sambungan yang disokong. Masukkan `.xlsx` untuk mencari buku kerja. |

## Artifak Claude dan halaman HTML

![Artifak HTML dibuka sebagai halaman penuh, dengan lencana claude dalam senarai nota](../../Docs/Images/artifact.png)

Minta Claude menyimpan artifak ke Folio dan ia menjadi fail `.html` dalam peti besi anda. Folio membaca metadata dalam fail, menunjukkan lencana `claude` berwarna jingga dalam senarai nota dan membuka artifak sebagai halaman penuh. Anda boleh memautkannya daripada nota dengan `[[Sales Dashboard.html]]`.

Skrip dan akses rangkaian dimatikan sehingga anda membenarkannya untuk sesuatu fail. Artifak lama yang anda salin sendiri mungkin tiada metadata dan oleh itu tiada lencana.

## Ejen dan MCP

![Sambungan ejen dalam Tetapan](../../Docs/Images/mcp.png)

Folio menyertakan pelayan MCP dan alat baris perintah. Sambungkan Claude Code, Codex, Cursor, Antigravity, Grok atau OpenCode dalam Tetapan, kemudian pilih folder dan sama ada ejen boleh menulis.

- Cari nota, baca satu bahagian, ikuti pautan dan senaraikan tag atau tugasan.
- Ubah satu bahagian, senarai semak atau sel hamparan. Perubahan pada teks sedia ada boleh dipratonton dahulu.
- Simpan artifak serta cipta nota dan buku kerja.
- Teks sebelum setiap perubahan pada nota kekal dalam sejarah semakan.

Lihat [panduan ejen](../../Docs/Agents.md) (bahasa Korea).

## Menulis dan mencari

![Pengeditan visual dengan gambar rajah Mermaid dalam penampilan gelap](../../Docs/Images/dark.png)

- Markdown berkuat kuasa semasa anda menaip, dan `/` membuka menu blok.
- Petak info, jadual, blok kod dan gambar rajah Mermaid muncul dalam nota.
- `⌘P` mencari nota, `⌘L` mencari folder dan `⇧⌘F` mencari teks dalam peti besi.
- `#tag` mengumpulkan nota. Mulakan dengan `#` dalam `⌘P` untuk mencari tag.
- `⇧⌘H` membandingkan dan memulihkan versi terdahulu.

![Mencari tag](../../Docs/Images/tags.png)

## Fail anda kekal milik anda

- Folio memeriksa fail sekali lagi sebelum menyimpan dan tidak menulis ganti perubahan daripada aplikasi lain.
- Nota, indeks carian dan sejarah kekal pada Mac anda. Folio tiada akaun dan tiada perkhidmatan awan.
- Antara muka tersedia dalam 29 bahasa dan mengikut bahasa Mac anda.

## Pelan hala tuju

Kami sedang meneroka idea berikut. Tarikh keluaran belum ditetapkan.

- **Ejen AI dalam aplikasi.** Minta ejen mencari nota berkaitan atau mencadangkan suntingan terus dalam Folio.
- **Aplikasi mudah alih.** Baca dan edit nota pada telefon anda.
- **Sokongan Windows.** Buka vault dan edit nota dalam Folio pada Windows.

## Muat Turun

[**Muat turun Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Nyahzip fail dan alihkan Folio ke folder Aplikasi. Anda memerlukan macOS 15 atau lebih baharu dan Mac dengan cip Apple. App ini dinotari oleh Apple dan memberitahu anda apabila ada versi baharu.

## Bina

Anda memerlukan macOS 15 atau lebih baharu, Swift 6.2 atau lebih baharu dan Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` mencipta `dist/release/Folio.app`.

## Lagi

- [Panduan](../../Docs/Guide.md) (bahasa Inggeris): semua ciri, pintasan dan had
- [Menyumbang](../../AGENTS.md) (bahasa Inggeris): peraturan keselamatan fail dan memori, serta cara menguji
- [Rekod ujian](../../Docs/Verification.md) (bahasa Korea)
