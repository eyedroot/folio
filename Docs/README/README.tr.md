<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio simgesi"></p>
<h1 align="center">Folio</h1>
<p align="center">Markdown notları yazın ve Excel çalışma kitaplarını (<code>.xlsx</code>) tek bir yerel macOS uygulamasında düzenleyin.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Folio’yu indir</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.10">v0.1.10</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · Türkçe · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Folio’da resim, bilgi kutusu ve yapılacaklar listesi içeren bir not](../../Docs/Images/notes.png)

Mac’inizdeki bir klasörü Folio kasası olarak açın. Obsidian kasasındaki veya iCloud Drive’daki notlar dahil dosyalarınız yerinde kalır.

## Excel çalışma kitapları (`.xlsx`)

Kalem menüsünden bir Markdown notu veya Excel çalışma kitabı seçin. Çalışma kitabı oluşturmak için `⇧⌘N` tuşlarına basın veya notlarınızla aynı listeden bir `.xlsx` dosyası açın. Bu üç aylık bütçede `E8` hücresi altı kategoriyi `=SUM(E2:E7)` ile toplar. Bir gideri değiştirdiğinizde toplam ve yüzdeler güncellenir.

![Folio’da E8 formülü ve hesaplanan toplamla Q4 Budget.xlsx](../../Docs/Images/spreadsheet.png)

[Örnek çalışma kitabını indir (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.10/Q4-Budget.xlsx)

Folio’da oluşturduğunuz çalışma kitaplarına sayfa ekleyebilir, sütunları yeniden boyutlandırabilir, hücreleri biçimlendirebilir ve `SUM`, `AVERAGE`, `IF` gibi formülleri hesaplayabilirsiniz. Dosyalar Excel ve Numbers’da da açılır. Bir aralık seçip biçimlendirmek için `⌘1` tuşlarına basın veya grafik oluşturmak için Ekle → Grafik’i seçin.

Diğer uygulamalarla kaydedilen çalışma kitaplarında Folio özgün biçimlendirmeyi dosyada korur ve düzenlemeyi hücre değerleriyle sınırlar. Paylaşılan veya dizi formülleri içeren çalışma kitaplarındaki değişiklikler dahil güvenli olmayan kayıtları engeller.

## Desteklenen dosyalar

| Biçim | Uzantılar | Folio’da |
| --- | --- | --- |
| Markdown | `.md` | Notları görsel olarak veya Markdown kaynağıyla okuyun ve düzenleyin. |
| Excel | `.xlsx` | Formüller ve biçimlendirme içeren çalışma kitapları oluşturun ve düzenleyin. |
| HTML | `.html`, `.htm` | Sayfaları görüntüleyin. Betikler ve ağ erişimi varsayılan olarak kapalıdır. |
| PDF | `.pdf` | Okuyun, arayın, yakınlaştırın ve `[[Guide.pdf#page=2]]` gibi sayfa bağlantılarını açın. |
| JSON | `.json` | Sözdizimi vurgulama ve satır numaralarıyla okuyun; kaynak ve girintili görünümler arasında geçin. |
| CSV | `.csv` | Satırları ve sütunları görüntüleyin. Formüller metin olarak kalır. |
| Excel 97–2003 | `.xls` | Çalışma kitabını macOS Hızlı Bak ile önizleyin. |

Markdown notları Folio’da açılır. [**Ayarlar → Dosya Açma**](../../Docs/Images/file-opening.png) bölümünde diğer 6 dosya türü (HTML, .html ve .htm uzantılarını kapsar) için Folio’yu veya Mac’in saptanmış uygulamasını seçin. Yalnızca Markdown ve XLSX düzenlenebilir. Diğer uygulamayı bir kez kullanmak için bir dosyaya sağ tıklayın.

## Öne çıkanlar

| | |
| --- | --- |
| **Birden fazla kasa** | İş ve kişisel klasörleri birlikte açık tutun ve kenar çubuğunda aralarında geçin. |
| **Notlardaki tablolar** | Satır ve sütunların sırasını değiştirmek için sürükleyin. Hücreleri birleştirin, metni hizalayın, dolgu ve kenarlık renkleriyle çizgi genişliklerini ayarlayın. |
| **Claude artifact’leri** | Artifact’leri kasaya kaydedin. Folio onları tanır ve `claude` rozetiyle işaretler. |
| **MCP sunucusu** | Claude Code, Codex, Cursor ve diğer aracıların 25 araçla notlarınız üzerinde çalışmasını sağlayın. |
| [**Dosya türüne göre ara**](../../Docs/Images/file-types.png) | Desteklenen tüm uzantıları görmek için `⌘P` tuşlarına basıp `.` yazın. Çalışma kitaplarını bulmak için `.xlsx` girin. |

## Claude artifact’leri ve HTML sayfaları

![Tam sayfa açılmış bir HTML artifact’i ve not listesinde claude rozeti](../../Docs/Images/artifact.png)

Claude’dan bir artifact’i Folio’ya kaydetmesini isteyin; kasanızda bir `.html` dosyası olur. Folio dosyadaki üst veriyi okur, not listesinde turuncu bir `claude` rozeti gösterir ve artifact’i tam sayfa olarak açar. Bir nottan `[[Sales Dashboard.html]]` ile ona bağlantı verebilirsiniz.

Betikler ve ağ erişimi, siz bir dosya için izin verene kadar kapalıdır. Kendiniz kopyaladığınız eski bir artifact’te üst veri, dolayısıyla rozet bulunmayabilir.

## Aracılar ve MCP

![Ayarlar’daki aracı bağlantıları](../../Docs/Images/mcp.png)

Folio bir MCP sunucusu ve bir komut satırı aracı içerir. Ayarlar’da Claude Code, Codex, Cursor, Antigravity, Grok veya OpenCode’u bağlayın; klasörü ve aracının yazıp yazamayacağını seçin.

- Notlarda arama yapın, tek bir bölümü okuyun, bağlantıları izleyin ve etiketleri veya görevleri listeleyin.
- Bir bölümü, yapılacaklar listesini veya hesap tablosu hücrelerini değiştirin. Mevcut metindeki değişiklikler önce önizlenebilir.
- Artifact’leri kaydedin, notlar ve çalışma kitapları oluşturun.
- Bir nottaki her değişiklikten önceki metin sürüm geçmişinde kalır.

[Aracı kılavuzuna](../../Docs/Agents.md) (Korece) bakın.

## Yazma ve bulma

![Koyu görünümde Mermaid diyagramıyla görsel düzenleme](../../Docs/Images/dark.png)

- Markdown siz yazarken uygulanır ve `/` bir blok menüsü açar.
- Bilgi kutuları, tablolar, kod blokları ve Mermaid diyagramları notun içinde görünür.
- `⌘P` notları, `⌘L` klasörleri bulur; `⇧⌘F` kasadaki metinde arama yapar.
- `#etiketler` notları gruplar. Bir etiket bulmak için `⌘P` içinde `#` ile başlayın.
- `⇧⌘H` önceki sürümleri karşılaştırır ve geri yükler.

![Bir etiketi bulma](../../Docs/Images/tags.png)

## Dosyalarınız sizin kalır

- Folio kaydetmeden önce dosyayı yeniden denetler ve başka bir uygulamadan gelen değişikliğin üzerine yazmaz.
- Notlar, arama dizini ve geçmiş Mac’inizde kalır. Folio’da hesap veya bulut hizmeti yoktur.
- Arayüz 29 dilde kullanılabilir ve Mac’inizin dilini izler.

## Yol haritası

Aşağıdaki fikirleri araştırıyoruz. Yayın tarihleri henüz belirlenmedi.

- **Uygulama içi AI aracıları.** Bir aracıdan ilgili notları bulmasını veya doğrudan Folio’da düzenleme önermesini isteyin.
- **Mobil uygulama.** Notlarınızı telefonunuzda okuyun ve düzenleyin.
- **Windows desteği.** Windows’ta Folio ile kasanızı açın ve notlarınızı düzenleyin.

## İndirme

[**Folio’yu indir**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Dosyayı açın ve Folio’yu Uygulamalar klasörüne taşıyın. macOS 15 veya sonrası ve Apple çipli bir Mac gerekir. Uygulama Apple tarafından onaylanmıştır ve yeni bir sürüm çıktığında haber verir.

## Derleme

macOS 15 veya sonrası, Swift 6.2 veya sonrası ve Xcode gerekir.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build`, `dist/release/Folio.app` dosyasını oluşturur.

## Daha fazlası

- [Kılavuz](../../Docs/Guide.md) (İngilizce): tüm özellikler, kısayollar ve sınırlar
- [Katkıda bulunma](../../AGENTS.md) (İngilizce): dosya güvenliği ve bellek kuralları ile test yöntemi
- [Test kaydı](../../Docs/Verification.md) (Korece)
