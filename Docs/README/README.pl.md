<p align="center"><img src="../../Resources/Folio-Mint.svg" width="112" alt="Ikona Folio"></p>
<h1 align="center">Folio</h1>
<p align="center">Pisz notatki Markdown i edytuj skoroszyty Excel (<code>.xlsx</code>) w jednej natywnej aplikacji macOS.</p>
<p align="center"><a href="https://github.com/eyedroot/folio/releases/latest/download/Folio.zip"><strong>Pobierz Folio</strong></a> · <a href="https://github.com/eyedroot/folio/releases/tag/v0.1.12">v0.1.12</a> · macOS 15+ · Apple silicon</p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.ko.md">한국어</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.pt-PT.md">Português (Portugal)</a> · <a href="README.nl.md">Nederlands</a> · <a href="README.sv.md">Svenska</a> · <a href="README.da.md">Dansk</a> · <a href="README.nb.md">Norsk bokmål</a> · <a href="README.fi.md">Suomi</a> · Polski · <a href="README.cs.md">Čeština</a> · <a href="README.hu.md">Magyar</a> · <a href="README.ro.md">Română</a> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a> · <a href="README.el.md">Ελληνικά</a> · <a href="README.tr.md">Türkçe</a> · <a href="README.vi.md">Tiếng Việt</a> · <a href="README.th.md">ไทย</a> · <a href="README.id.md">Bahasa Indonesia</a> · <a href="README.ms.md">Bahasa Melayu</a> · <a href="README.hi.md">हिन्दी</a></p>

![Notatka w Folio z obrazkiem, ramką i listą kontrolną](../../Docs/Images/notes.png)

Otwórz folder na Macu jako sejf Folio. Pliki pozostają na swoim miejscu, także notatki w sejfie Obsidian lub na iCloud Drive.

## Skoroszyty Excel (`.xlsx`)

W menu ołówka wybierz notatkę Markdown lub skoroszyt programu Excel. Naciśnij `⇧⌘N`, aby utworzyć skoroszyt, lub otwórz plik `.xlsx` z tej samej listy co notatki. W tym budżecie kwartalnym komórka `E8` sumuje sześć kategorii za pomocą `=SUM(E2:E7)`. Po zmianie wydatku suma i wartości procentowe zostaną zaktualizowane.

![Q4 Budget.xlsx w Folio z formułą komórki E8 i obliczoną sumą](../../Docs/Images/spreadsheet.png)

[Pobierz przykładowy skoroszyt (Q4 Budget.xlsx)](https://github.com/eyedroot/folio/releases/download/v0.1.12/Q4-Budget.xlsx)

W skoroszytach utworzonych w Folio można dodawać arkusze, zmieniać szerokość kolumn, formatować komórki i obliczać formuły takie jak `SUM`, `AVERAGE` i `IF`. Pliki otwierają się także w Excelu i Numbers. Zaznacz zakres i naciśnij `⌘1`, aby go sformatować, lub wybierz Wstaw → Wykres, aby utworzyć wykres.

W skoroszytach zapisanych przez inne aplikacje Folio zachowuje oryginalne formatowanie w pliku i pozwala zmieniać tylko wartości komórek. Blokuje niebezpieczny zapis, w tym zmiany skoroszytów ze współdzielonymi formułami lub formułami tablicowymi.

## Obsługiwane pliki

| Format | Rozszerzenia | W Folio |
| --- | --- | --- |
| Markdown | `.md` | Czytaj i edytuj notatki wizualnie lub jako źródło Markdown. |
| Excel | `.xlsx` | Twórz i edytuj skoroszyty z formułami i formatowaniem. |
| HTML | `.html`, `.htm` | Wyświetlaj strony. Skrypty i dostęp do sieci są domyślnie wyłączone. |
| PDF | `.pdf` | Czytaj, szukaj, powiększaj i otwieraj odsyłacze do stron, takie jak `[[Guide.pdf#page=2]]`. |
| JSON | `.json` | Czytaj z wyróżnianiem składni i numerami wierszy. Przełączaj widok źródłowy i widok z wcięciami. |
| CSV | `.csv` | Wyświetlaj wiersze i kolumny. Formuły pozostają tekstem. |
| Excel 97–2003 | `.xls` | Wyświetl podgląd skoroszytu za pomocą funkcji Szybki podgląd w macOS. |

Notatki Markdown otwierają się w Folio. W [**Ustawienia → Otwieranie plików**](../../Docs/Images/file-opening.png) wybierz Folio lub domyślną aplikację Maca dla pozostałych 6 typów plików (HTML obejmuje .html i .htm). Edytować można tylko pliki Markdown i XLSX. Kliknij plik prawym przyciskiem, aby jednorazowo użyć drugiej aplikacji.

## Najważniejsze funkcje

| | |
| --- | --- |
| **Wiele sejfów** | Miej otwarte foldery służbowe i osobiste oraz przełączaj się między nimi na pasku bocznym. |
| **Tabele w notatkach** | Przeciągaj wiersze i kolumny, aby zmienić ich kolejność. Scalaj komórki, wyrównuj tekst oraz zmieniaj wypełnienie, kolory obramowania i szerokość linii. |
| **Artefakty Claude** | Zapisuj artefakty w sejfie. Folio je rozpoznaje i oznacza plakietką `claude`. |
| **Serwer MCP** | Pozwól Claude Code, Codex, Cursor i innym agentom pracować z Twoimi notatkami za pomocą 25 narzędzi. |
| [**Szukaj według typu pliku**](../../Docs/Images/file-types.png) | Naciśnij `⌘P` i wpisz `.`, aby zobaczyć wszystkie obsługiwane rozszerzenia. Wpisz `.xlsx`, aby znaleźć skoroszyty. |

## Artefakty Claude i strony HTML

![Artefakt HTML otwarty jako pełna strona, z plakietką claude na liście notatek](../../Docs/Images/artifact.png)

Poproś Claude o zapisanie artefaktu w Folio, a stanie się on plikiem `.html` w Twoim sejfie. Folio odczytuje metadane z pliku, pokazuje pomarańczową plakietkę `claude` na liście notatek i otwiera artefakt jako pełną stronę. Możesz utworzyć do niego łącze z notatki za pomocą `[[Sales Dashboard.html]]`.

Skrypty i dostęp do sieci są wyłączone, dopóki nie zezwolisz na nie dla danego pliku. Starszy artefakt skopiowany ręcznie może nie mieć metadanych, a więc i plakietki.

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
- `⇧⌘H` porównuje i przywraca wcześniejsze wersje.

![Wyszukiwanie tagu](../../Docs/Images/tags.png)

## Twoje pliki pozostają Twoje

- Przed zapisem Folio ponownie sprawdza plik i nie nadpisuje zmian dokonanych przez inną aplikację.
- Notatki, indeks wyszukiwania i historia pozostają na Twoim Macu. Folio nie ma kont ani usługi w chmurze.
- Interfejs jest dostępny w 29 językach i korzysta z języka Twojego Maca.

## Plany

Rozważamy poniższe pomysły. Daty wydania nie zostały ustalone.

- **Agenci AI w aplikacji.** Poproś agenta o znalezienie powiązanych notatek lub zaproponowanie zmian bezpośrednio w Folio.
- **Aplikacja mobilna.** Czytaj i edytuj notatki na telefonie.
- **Obsługa Windows.** Otwórz sejf i edytuj notatki w Folio na Windows.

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
