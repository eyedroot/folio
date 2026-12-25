<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Folio simgesi"></p>
<h1 align="center">Folio</h1>
<p align="center">Notlar, hesap tabloları ve web sayfaları, sıradan dosyalardan oluşan tek bir klasörde.<br>macOS için yerel, Markdown öncelikli bir uygulama.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · <a href="README.pl.md">Polski</a> · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · Türkçe · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Folio’da resim, bilgi kutusu ve yapılacaklar listesi içeren bir not](../../Docs/Images/notes.png)

Folio, Mac’inizdeki bir klasörü kasa olarak açar. Notlar Markdown dosyaları, hesap tabloları Excel dosyaları, sayfalar da HTML dosyalarıdır; bu yüzden diğer tüm uygulamalar da onları okuyabilir. Mevcut bir Obsidian kasası veya bir iCloud Drive klasörü olduğu gibi çalışır.

## Öne çıkanlar

| | |
| --- | --- |
| **Markdown notları** | Görsel olarak veya kaynakta düzenleyin. İkisi de aynı `.md` dosyasını okur ve yazar. |
| **Excel hesap tabloları** | Formüller ve biçimler içeren gerçek `.xlsx` çalışma kitapları oluşturun ve düzenleyin. |
| **HTML sayfaları** | `.html` dosyalarını notlarınızın yanında tam sayfa olarak açın. |
| **Claude artifact’leri** | Artifact’leri kasaya kaydedin. Folio onları tanır ve `claude` rozetiyle işaretler. |
| **MCP sunucusu** | Claude Code, Codex, Cursor ve diğer aracıların 24 araçla notlarınız üzerinde çalışmasını sağlayın. |
| **Hızlı ve hafif** | Release derlemesiyle ölçüldüğünde, boştayken yaklaşık 90 MiB bellek kullanır. |

## Claude artifact’leri ve HTML sayfaları

![Tam sayfa açılmış bir HTML artifact’i ve not listesinde claude rozeti](../../Docs/Images/artifact.png)

Claude’dan bir artifact’i Folio’ya kaydetmesini isteyin; kasanızda bir `.html` dosyası olur. Folio dosyadaki üst veriyi okur, not listesinde turuncu bir `claude` rozeti gösterir ve artifact’i tam sayfa olarak açar. Bir nottan `[[Sales Dashboard.html]]` ile ona bağlantı verebilirsiniz.

Betikler ve ağ erişimi, siz bir dosya için izin verene kadar kapalıdır. Kendiniz kopyaladığınız eski bir artifact’te üst veri, dolayısıyla rozet bulunmayabilir.

## Excel hesap tabloları

![Formüller içeren bir bütçe çalışma kitabı](../../Docs/Images/spreadsheet.png)

Çalışma kitabı oluşturmak için `⇧⌘N` tuşlarına basın. Bu, Numbers’ta da açılan gerçek bir Excel dosyasıdır. Folio, `SUM`, `AVERAGE` ve `IF` gibi yaygın formülleri hesaplar. Bir çalışma kitabında güvenle düzenlenemeyen bölümler varsa Folio özgün dosyayı korur.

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
- `⌘H` önceki sürümleri karşılaştırır ve geri yükler.

![Bir etiketi bulma](../../Docs/Images/tags.png)

## Dosyalarınız sizin kalır

- Folio kaydetmeden önce dosyayı yeniden denetler ve başka bir uygulamadan gelen değişikliğin üzerine yazmaz.
- Notlar, arama dizini ve geçmiş Mac’inizde kalır. Folio’da hesap veya bulut hizmeti yoktur.
- Arayüz 29 dilde kullanılabilir ve Mac’inizin dilini izler.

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
