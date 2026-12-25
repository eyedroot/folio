<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="ไอคอน Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">โน้ต สเปรดชีต และหน้าเว็บ ในโฟลเดอร์เดียวที่เป็นไฟล์ธรรมดา<br>แอปเนทีฟสำหรับ macOS ที่ให้ความสำคัญกับ Markdown เป็นอันดับแรก</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · ไทย · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![โน้ตใน Folio ที่มีรูปภาพ คอลเอาต์ และเช็คลิสต์](../../Docs/Images/notes.png)

Folio เปิดโฟลเดอร์บน Mac ของคุณเป็นคลัง โน้ตคือไฟล์ Markdown สเปรดชีตคือไฟล์ Excel และหน้าเว็บคือไฟล์ HTML แอปอื่นทุกแอปจึงยังอ่านได้ คลัง Obsidian ที่มีอยู่หรือโฟลเดอร์ใน iCloud Drive ก็ใช้ได้ทันที

## จุดเด่น

| | |
| --- | --- |
| **โน้ต Markdown** | แก้ไขแบบภาพหรือในซอร์ส ทั้งสองแบบอ่านและเขียนไฟล์ `.md` เดียวกัน |
| **สเปรดชีต Excel** | สร้างและแก้ไขเวิร์กบุ๊ก `.xlsx` ของจริง พร้อมสูตรและรูปแบบ |
| **หน้า HTML** | เปิดไฟล์ `.html` เป็นหน้าเต็มเคียงข้างโน้ตของคุณ |
| **อาร์ติแฟกต์ของ Claude** | บันทึกอาร์ติแฟกต์ลงในคลัง Folio จะจดจำและติดป้าย `claude` ให้ |
| **เซิร์ฟเวอร์ MCP** | ให้ Claude Code, Codex, Cursor และเอเจนต์อื่นๆ ทำงานกับโน้ตของคุณผ่านเครื่องมือ 24 รายการ |
| **เร็วและเบา** | ใช้หน่วยความจำประมาณ 90 MiB ขณะไม่ได้ใช้งาน วัดจากบิลด์ Release |

## อาร์ติแฟกต์ของ Claude และหน้า HTML

![อาร์ติแฟกต์ HTML ที่เปิดเป็นหน้าเต็ม พร้อมป้าย claude ในรายการโน้ต](../../Docs/Images/artifact.png)

ขอให้ Claude บันทึกอาร์ติแฟกต์ลงใน Folio แล้วอาร์ติแฟกต์นั้นจะกลายเป็นไฟล์ `.html` ในคลังของคุณ Folio จะอ่านเมทาดาทาในไฟล์ แสดงป้าย `claude` สีส้มในรายการโน้ต และเปิดอาร์ติแฟกต์เป็นหน้าเต็ม คุณลิงก์ไปยังไฟล์นี้จากโน้ตได้ด้วย `[[Sales Dashboard.html]]`

สคริปต์และการเข้าถึงเครือข่ายจะปิดอยู่จนกว่าคุณจะอนุญาตสำหรับไฟล์นั้น อาร์ติแฟกต์เก่าที่คุณคัดลอกเข้ามาเองอาจไม่มีเมทาดาทา จึงไม่มีป้าย

## สเปรดชีต Excel

![เวิร์กบุ๊กงบประมาณที่มีสูตร](../../Docs/Images/spreadsheet.png)

กด `⇧⌘N` เพื่อสร้างเวิร์กบุ๊ก ซึ่งเป็นไฟล์ Excel ของจริงที่เปิดใน Numbers ได้ด้วย Folio คำนวณสูตรทั่วไป เช่น `SUM`, `AVERAGE` และ `IF` หากเวิร์กบุ๊กมีส่วนที่แก้ไขอย่างปลอดภัยไม่ได้ Folio จะเก็บต้นฉบับไว้

## เอเจนต์และ MCP

![การเชื่อมต่อเอเจนต์ในการตั้งค่า](../../Docs/Images/mcp.png)

Folio มีเซิร์ฟเวอร์ MCP และเครื่องมือบรรทัดคำสั่งในตัว เชื่อมต่อ Claude Code, Codex, Cursor, Antigravity, Grok หรือ OpenCode ในการตั้งค่า แล้วเลือกโฟลเดอร์และเลือกว่าจะให้เอเจนต์เขียนได้หรือไม่

- ค้นหาโน้ต อ่านทีละส่วน ตามลิงก์ และแสดงรายการแท็กหรืองาน
- เปลี่ยนส่วนของโน้ต เช็คลิสต์ หรือเซลล์สเปรดชีต การเปลี่ยนแปลงข้อความที่มีอยู่สามารถดูตัวอย่างก่อนได้
- บันทึกอาร์ติแฟกต์ และสร้างโน้ตกับเวิร์กบุ๊ก
- ข้อความก่อนการเปลี่ยนแปลงโน้ตแต่ละครั้งจะยังอยู่ในประวัติการแก้ไข

ดู[คู่มือสำหรับเอเจนต์](../../Docs/Agents.md) (ภาษาเกาหลี)

## การเขียนและการค้นหา

![การแก้ไขแบบภาพที่มีแผนภาพ Mermaid ในโหมดมืด](../../Docs/Images/dark.png)

- Markdown มีผลทันทีขณะพิมพ์ และ `/` จะเปิดเมนูบล็อก
- คอลเอาต์ ตาราง บล็อกโค้ด และแผนภาพ Mermaid แสดงอยู่ในโน้ต
- `⌘P` ค้นหาโน้ต `⌘L` ค้นหาโฟลเดอร์ และ `⇧⌘F` ค้นหาข้อความในคลัง
- `#แท็ก` ใช้จัดกลุ่มโน้ต พิมพ์ `#` นำหน้าใน `⌘P` เพื่อค้นหาแท็ก
- `⌘H` เปรียบเทียบและกู้คืนเวอร์ชันก่อนหน้า

![การค้นหาแท็ก](../../Docs/Images/tags.png)

## ไฟล์ของคุณยังเป็นของคุณ

- Folio ตรวจสอบไฟล์อีกครั้งก่อนบันทึก และไม่เขียนทับการเปลี่ยนแปลงจากแอปอื่น
- โน้ต ดัชนีการค้นหา และประวัติอยู่บน Mac ของคุณ Folio ไม่มีบัญชีและไม่มีบริการคลาวด์
- อินเทอร์เฟซมีให้ใช้ 29 ภาษา และใช้ตามภาษาของ Mac

## ดาวน์โหลด

[**ดาวน์โหลด Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

แตกไฟล์แล้วย้าย Folio ไปยังโฟลเดอร์แอปพลิเคชัน คุณต้องมี macOS 15 ขึ้นไป และ Mac ที่มี Apple ชิป แอปผ่านการรับรองจาก Apple และจะแจ้งให้ทราบเมื่อมีเวอร์ชันใหม่

## การบิลด์

คุณต้องมี macOS 15 ขึ้นไป Swift 6.2 ขึ้นไป และ Xcode

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` จะสร้าง `dist/release/Folio.app`

## ข้อมูลเพิ่มเติม

- [คู่มือ](../../Docs/Guide.md) (ภาษาอังกฤษ): ฟีเจอร์ ปุ่มลัด และข้อจำกัดทั้งหมด
- [การมีส่วนร่วม](../../AGENTS.md) (ภาษาอังกฤษ): กฎเรื่องความปลอดภัยของไฟล์และหน่วยความจำ และวิธีทดสอบ
- [บันทึกการทดสอบ](../../Docs/Verification.md) (ภาษาเกาหลี)
