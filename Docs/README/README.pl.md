<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ikona Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Notatki, arkusze kalkulacyjne i strony internetowe w jednym folderze zwykłych plików.<br>Natywna aplikacja na macOS, w której Markdown jest na pierwszym miejscu.</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · Polski · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Notatka w Folio z obrazkiem, ramką i listą kontrolną](../../Docs/Images/notes.png)

Folio otwiera folder na Macu jako sejf. Notatki to pliki Markdown, arkusze kalkulacyjne to pliki Excel, a strony to pliki HTML, więc każda inna aplikacja nadal może je odczytać. Istniejący sejf Obsidian lub folder iCloud Drive działa bez żadnych zmian.

## Najważniejsze funkcje

| | |
| --- | --- |
| **Notatki Markdown** | Edytuj wizualnie lub w źródle. Oba tryby odczytują i zapisują ten sam plik `.md`. |
| **Arkusze Excel** | Twórz i edytuj prawdziwe skoroszyty `.xlsx` z formułami i formatowaniem. |
| **Strony HTML** | Otwieraj pliki `.html` jako pełne strony obok notatek. |
| **Artefakty Claude** | Zapisuj artefakty w sejfie. Folio je rozpoznaje i oznacza plakietką `claude`. |
| **Serwer MCP** | Pozwól Claude Code, Codex, Cursor i innym agentom pracować z Twoimi notatkami za pomocą 24 narzędzi. |
| **Szybka i lekka** | Około 90 MiB pamięci w bezczynności, zmierzone na kompilacji Release. |

## Artefakty Claude i strony HTML

![Artefakt HTML otwarty jako pełna strona, z plakietką claude na liście notatek](../../Docs/Images/artifact.png)

Poproś Claude o zapisanie artefaktu w Folio, a stanie się on plikiem `.html` w Twoim sejfie. Folio odczytuje metadane z pliku, pokazuje pomarańczową plakietkę `claude` na liście notatek i otwiera artefakt jako pełną stronę. Możesz utworzyć do niego łącze z notatki za pomocą `[[Sales Dashboard.html]]`.

Skrypty i dostęp do sieci są wyłączone, dopóki nie zezwolisz na nie dla danego pliku. Starszy artefakt skopiowany ręcznie może nie mieć metadanych, a więc i plakietki.

## Arkusze Excel

![Skoroszyt z budżetem i formułami](../../Docs/Images/spreadsheet.png)

Naciśnij `⇧⌘N`, aby utworzyć skoroszyt. To prawdziwy plik Excel, który otwiera się także w Numbers. Folio oblicza popularne formuły, takie jak `SUM`, `AVERAGE` i `IF`. Jeśli skoroszyt ma części, których nie można bezpiecznie edytować, Folio zachowuje oryginał.

## Agenci i MCP

![Połączenia z agentami w Ustawieniach](../../Docs/Images/mcp.png)

Folio zawiera serwer MCP i narzędzie wiersza poleceń. Połącz Claude Code, Codex, Cursor, Antigravity, Grok lub OpenCode w Ustawieniach oraz wybierz folder i to, czy agent może zapisywać.

- Przeszukuj notatki, czytaj pojedynczą sekcję, podążaj za łączami i wyświetlaj listy tagów lub zadań.
- Zmieniaj sekcję, listę kontrolną lub komórki arkusza. Zmiany w istniejącym tekście można najpierw podejrzeć.
- Zapisuj artefakty oraz twórz notatki i skoroszyty.
- Tekst sprzed każdej zmiany notatki pozostaje w historii wersji.

Zobacz [przewodnik po agentach](../../Docs/Agents.md) (po koreańsku).

## Pisanie i wyszukiwanie

![Edycja wizualna z diagramem Mermaid w ciemnym wyglądzie](../../Docs/Images/dark.png)

- Markdown działa już podczas pisania, a `/` otwiera menu bloków.
- Ramki, tabele, bloki kodu i diagramy Mermaid wyświetlają się w notatce.
- `⌘P` wyszukuje notatki, `⌘L` wyszukuje foldery, a `⇧⌘F` przeszukuje tekst sejfu.
- `#tags` grupują notatki. Aby znaleźć tag, zacznij od `#` w `⌘P`.
- `⌘H` porównuje i przywraca wcześniejsze wersje.

![Wyszukiwanie tagu](../../Docs/Images/tags.png)

## Twoje pliki pozostają Twoje

- Przed zapisem Folio ponownie sprawdza plik i nie nadpisuje zmian dokonanych przez inną aplikację.
- Notatki, indeks wyszukiwania i historia pozostają na Twoim Macu. Folio nie ma kont ani usługi w chmurze.
- Interfejs jest dostępny w 29 językach i korzysta z języka Twojego Maca.

## Pobieranie

[**Pobierz Folio**](https://github.com/eyedroot/folio/releases/latest/download/Folio.zip)

Rozpakuj plik i przenieś Folio do folderu Aplikacje. Potrzebujesz macOS 15 lub nowszego i Maca z układem scalonym Apple. Aplikacja jest poświadczona przez Apple i informuje o nowej wersji.

## Kompilacja

Potrzebujesz macOS 15 lub nowszego, Swift 6.2 lub nowszego i Xcode.

```sh
git clone https://github.com/eyedroot/folio.git
cd folio
make run
```

`make build` tworzy `dist/release/Folio.app`.

## Więcej

- [Przewodnik](../../Docs/Guide.md) (po angielsku): wszystkie funkcje, skróty i ograniczenia
- [Współtworzenie](../../AGENTS.md) (po angielsku): zasady bezpieczeństwa plików i pamięci oraz sposób testowania
- [Zapis testów](../../Docs/Verification.md) (po koreańsku)
