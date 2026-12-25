<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ikon Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Nota, hamparan dan halaman web dalam satu folder berisi fail biasa.<br>Aplikasi asli untuk macOS yang mengutamakan Markdown.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · Bahasa Melayu · <a href="README.hi.md">हिन्दी</a></p>

![Nota dalam Folio dengan gambar, petak info dan senarai semak](../../Docs/Images/notes.png)

Folio membuka folder pada Mac anda sebagai peti besi. Nota ialah fail Markdown, hamparan ialah fail Excel dan halaman ialah fail HTML, jadi semua aplikasi lain masih boleh membacanya. Peti besi Obsidian sedia ada atau folder iCloud Drive boleh terus digunakan.

## Sorotan

| | |
| --- | --- |
| **Nota Markdown** | Edit secara visual atau dalam sumber. Kedua-duanya membaca dan menulis fail `.md` yang sama. |
| **Hamparan Excel** | Cipta dan edit buku kerja `.xlsx` sebenar dengan formula dan format. |
| **Halaman HTML** | Buka fail `.html` sebagai halaman penuh di sebelah nota anda. |
| **Artifak Claude** | Simpan artifak ke peti besi. Folio mengenalinya dan menandakannya dengan lencana `claude`. |
| **Pelayan MCP** | Benarkan Claude Code, Codex, Cursor dan ejen lain bekerja dengan nota anda melalui 24 alat. |
| **Pantas dan ringan** | Kira-kira 90 MiB memori semasa melahu, diukur dengan binaan Release. |

## Artifak Claude dan halaman HTML

![Artifak HTML dibuka sebagai halaman penuh, dengan lencana claude dalam senarai nota](../../Docs/Images/artifact.png)

Minta Claude menyimpan artifak ke Folio dan ia menjadi fail `.html` dalam peti besi anda. Folio membaca metadata dalam fail, menunjukkan lencana `claude` berwarna jingga dalam senarai nota dan membuka artifak sebagai halaman penuh. Anda boleh memautkannya daripada nota dengan `[[Sales Dashboard.html]]`.

Skrip dan akses rangkaian dimatikan sehingga anda membenarkannya untuk sesuatu fail. Artifak lama yang anda salin sendiri mungkin tiada metadata dan oleh itu tiada lencana.

## Hamparan Excel

![Buku kerja belanjawan dengan formula](../../Docs/Images/spreadsheet.png)

Tekan `⇧⌘N` untuk mencipta buku kerja. Ia fail Excel sebenar yang turut boleh dibuka dalam Numbers. Folio mengira formula biasa seperti `SUM`, `AVERAGE` dan `IF`. Jika buku kerja mempunyai bahagian yang tidak boleh diedit dengan selamat, Folio mengekalkan yang asal.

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
- `⌘H` membandingkan dan memulihkan versi terdahulu.

![Mencari tag](../../Docs/Images/tags.png)

## Fail anda kekal milik anda

- Folio memeriksa fail sekali lagi sebelum menyimpan dan tidak menulis ganti perubahan daripada aplikasi lain.
- Nota, indeks carian dan sejarah kekal pada Mac anda. Folio tiada akaun dan tiada perkhidmatan awan.
- Antara muka tersedia dalam 29 bahasa dan mengikut bahasa Mac anda.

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
