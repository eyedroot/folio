<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ikon Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Tulis catatan Markdown dan edit buku kerja Excel (<code>.xlsx</code>) dalam satu aplikasi macOS native.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Unduh Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.13">v0.1.13</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · Bahasa Indonesia · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Catatan di Folio dengan gambar, callout, dan daftar centang](../../Docs/Images/notes.png)

Buka folder di Mac sebagai vault Folio. File tetap di tempatnya, termasuk catatan di vault Obsidian atau iCloud Drive.

## Buku kerja Excel (`.xlsx`)

Pilih catatan Markdown atau buku kerja Excel dari menu pensil. Tekan `⇧⌘N` untuk membuat buku kerja atau buka file `.xlsx` dari daftar yang sama dengan catatan. Dalam anggaran triwulan ini, sel `E8` menjumlahkan enam kategori dengan `=SUM(E2:E7)`. Ubah pengeluaran dan total serta persentasenya akan diperbarui.

![Q4 Budget.xlsx di Folio dengan rumus E8 dan total hasil perhitungan](../../Docs/Images/spreadsheet.png)

[Unduh contoh buku kerja (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.13/Q4-Budget.xlsx)

Dalam buku kerja yang dibuat di Folio, Anda dapat menambah sheet, mengubah lebar kolom, memformat sel, dan menghitung rumus seperti `SUM`, `AVERAGE`, dan `IF`. File juga dapat dibuka di Excel dan Numbers. Pilih rentang sel dan tekan `⌘1` untuk mengatur formatnya, atau pilih Sisipkan → Bagan untuk membuat bagan.

Untuk buku kerja yang disimpan oleh aplikasi lain, Folio mempertahankan format asli dalam file dan membatasi edit pada nilai sel. Penyimpanan yang tidak aman diblokir, termasuk perubahan pada buku kerja dengan rumus bersama atau array.

## File yang didukung

| Format | Ekstensi | Di Folio |
| --- | --- | --- |
| Markdown | `.md` | Baca dan edit catatan secara visual atau sebagai sumber Markdown. |
| Excel | `.xlsx` | Buat dan edit workbook dengan rumus dan pemformatan. |
| HTML | `.html`, `.htm` | Lihat halaman. Skrip dan akses jaringan dinonaktifkan secara default. |
| PDF | `.pdf` | Baca, cari, perbesar, dan ikuti tautan ke halaman seperti `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Baca dengan penyorotan sintaks dan nomor baris; beralih antara tampilan sumber dan berindentasi. |
| CSV | `.csv` | Lihat baris dan kolom. Rumus tetap sebagai teks. |
| Excel 97–2003 | `.xls` | Pratinjau workbook dengan Quick Look macOS. |

Catatan Markdown dibuka di Folio. Di [**Pengaturan → Pembukaan File**](../../Docs/Images/file-opening.png), pilih Folio atau app default Mac untuk 6 jenis file lainnya (HTML mencakup .html dan .htm). Hanya Markdown dan XLSX yang dapat diedit. Klik kanan file untuk menggunakan app lain satu kali.

## Sorotan

| | |
| --- | --- |
| **Beberapa vault** | Buka folder kerja dan pribadi bersama-sama dan beralih melalui bar samping. |
| **Tabel dalam catatan** | Seret untuk mengubah urutan baris dan kolom. Gabungkan sel, ratakan teks, dan atur warna isian, warna serta ketebalan garis batas. |
| **Artefak Claude** | Simpan artefak ke brankas. Folio mengenalinya dan menandainya dengan lencana `claude`. |
| **Server MCP** | Biarkan Claude Code, Codex, Cursor, dan agen lain bekerja dengan catatan Anda melalui 25 alat. |
| [**Cari berdasarkan jenis file**](../../Docs/Images/file-types.png) | Tekan `⌘P` dan ketik `.` untuk melihat semua ekstensi yang didukung. Masukkan `.xlsx` untuk mencari buku kerja. |

## Artefak Claude dan halaman HTML

![Artefak HTML yang terbuka sebagai halaman penuh, dengan lencana claude di daftar catatan](../../Docs/Images/artifact.png)

Minta Claude menyimpan artefak ke Folio, dan artefak itu menjadi file `.html` di brankas Anda. Folio membaca metadata di dalam file, menampilkan lencana `claude` berwarna oranye di daftar catatan, dan membuka artefak sebagai halaman penuh. Anda dapat menautkannya dari catatan dengan `[[Sales Dashboard.html]]`.

Skrip dan akses jaringan nonaktif sampai Anda mengizinkannya untuk suatu file. Artefak lama yang Anda salin sendiri mungkin tidak memiliki metadata sehingga tidak berlencana.

## Agen dan MCP

![Koneksi agen di Pengaturan](../../Docs/Images/mcp.png)

Folio menyertakan server MCP dan alat baris perintah. Hubungkan Claude Code, Codex, Cursor, Antigravity, Grok, atau OpenCode di Pengaturan, lalu pilih folder dan apakah agen boleh menulis.

- Cari catatan, baca satu bagian, ikuti tautan, dan daftar label atau tugas.
- Ubah satu bagian, daftar centang, atau sel spreadsheet. Perubahan pada teks yang sudah ada dapat dipratinjau terlebih dahulu.
- Simpan artefak serta buat catatan dan buku kerja.
- Teks sebelum setiap perubahan pada catatan tetap tersimpan di riwayat revisi.

Lihat [panduan agen](../../Docs/Agents.md) (bahasa Korea).

## Menulis dan mencari

![Edit visual dengan diagram Mermaid dalam tampilan gelap](../../Docs/Images/dark.png)

- Markdown diterapkan saat Anda mengetik, dan `/` membuka menu blok.
- Callout, tabel, blok kode, dan diagram Mermaid muncul di dalam catatan.
- `⌘P` mencari catatan, `⌘L` mencari folder, dan `⇧⌘F` mencari teks di brankas.
- `#label` mengelompokkan catatan. Awali dengan `#` di `⌘P` untuk mencari label.
- `⇧⌘H` membandingkan dan memulihkan versi sebelumnya.

![Mencari label](../../Docs/Images/tags.png)

## File Anda tetap milik Anda

- Folio memeriksa file sekali lagi sebelum menyimpan dan tidak menimpa perubahan dari aplikasi lain.
- Catatan, indeks pencarian, dan riwayat tetap berada di Mac Anda. Folio tidak memiliki akun maupun layanan cloud.
- Antarmuka tersedia dalam 29 bahasa dan mengikuti bahasa Mac Anda.

## Rencana

Kami sedang menjajaki ide berikut. Tanggal rilis belum ditetapkan.

- **Agen AI dalam aplikasi.** Minta agen mencari catatan terkait atau menyarankan perubahan langsung di Folio.
- **Aplikasi seluler.** Baca dan edit catatan di ponsel Anda.
- **Dukungan Windows.** Buka vault dan edit catatan di Folio pada Windows.

## Unduhan

[**Unduh Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Ekstrak file dan pindahkan Folio ke folder Aplikasi. Anda memerlukan macOS 15 atau lebih baru dan Mac dengan chip Apple. App ini dinotarisasi oleh Apple dan memberi tahu saat ada versi baru.

## Build

Anda memerlukan macOS 15 atau lebih baru, Swift 6.2 atau lebih baru, dan Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` membuat `dist/release/Folio.app`.

## Selengkapnya

- [Panduan](../../Docs/Guide.md) (bahasa Inggris): semua fitur, pintasan, dan batasan
- [Berkontribusi](../../AGENTS.md) (bahasa Inggris): aturan keamanan file dan memori, serta cara menguji
- [Catatan pengujian](../../Docs/Verification.md) (bahasa Korea)
