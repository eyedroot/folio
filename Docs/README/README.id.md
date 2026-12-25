<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ikon Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Catatan, spreadsheet, dan halaman web dalam satu folder berisi file biasa.<br>Aplikasi native untuk macOS yang mengutamakan Markdown.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · Bahasa Indonesia · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Catatan di Folio dengan gambar, callout, dan daftar centang](../../Docs/Images/notes.png)

Folio membuka folder di Mac Anda sebagai brankas. Catatan berupa file Markdown, spreadsheet berupa file Excel, dan halaman berupa file HTML, sehingga semua aplikasi lain tetap dapat membacanya. Brankas Obsidian yang sudah ada atau folder iCloud Drive dapat langsung digunakan.

## Sorotan

| | |
| --- | --- |
| **Catatan Markdown** | Edit secara visual atau di sumbernya. Keduanya membaca dan menulis file `.md` yang sama. |
| **Spreadsheet Excel** | Buat dan edit buku kerja `.xlsx` asli dengan rumus dan format. |
| **Halaman HTML** | Buka file `.html` sebagai halaman penuh di samping catatan Anda. |
| **Artefak Claude** | Simpan artefak ke brankas. Folio mengenalinya dan menandainya dengan lencana `claude`. |
| **Server MCP** | Biarkan Claude Code, Codex, Cursor, dan agen lain bekerja dengan catatan Anda melalui 24 alat. |
| **Cepat dan ringan** | Sekitar 90 MiB memori saat diam, diukur dengan build Release. |

## Artefak Claude dan halaman HTML

![Artefak HTML yang terbuka sebagai halaman penuh, dengan lencana claude di daftar catatan](../../Docs/Images/artifact.png)

Minta Claude menyimpan artefak ke Folio, dan artefak itu menjadi file `.html` di brankas Anda. Folio membaca metadata di dalam file, menampilkan lencana `claude` berwarna oranye di daftar catatan, dan membuka artefak sebagai halaman penuh. Anda dapat menautkannya dari catatan dengan `[[Sales Dashboard.html]]`.

Skrip dan akses jaringan nonaktif sampai Anda mengizinkannya untuk suatu file. Artefak lama yang Anda salin sendiri mungkin tidak memiliki metadata sehingga tidak berlencana.

## Spreadsheet Excel

![Buku kerja anggaran dengan rumus](../../Docs/Images/spreadsheet.png)

Tekan `⇧⌘N` untuk membuat buku kerja. Ini file Excel asli yang juga dapat dibuka di Numbers. Folio menghitung rumus umum seperti `SUM`, `AVERAGE`, dan `IF`. Jika buku kerja memiliki bagian yang tidak dapat diedit dengan aman, Folio mempertahankan file aslinya.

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
- `⌘H` membandingkan dan memulihkan versi sebelumnya.

![Mencari label](../../Docs/Images/tags.png)

## File Anda tetap milik Anda

- Folio memeriksa file sekali lagi sebelum menyimpan dan tidak menimpa perubahan dari aplikasi lain.
- Catatan, indeks pencarian, dan riwayat tetap berada di Mac Anda. Folio tidak memiliki akun maupun layanan cloud.
- Antarmuka tersedia dalam 29 bahasa dan mengikuti bahasa Mac Anda.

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
