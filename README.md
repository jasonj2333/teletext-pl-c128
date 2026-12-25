# Telegazeta C128 – konwerter

Pobiera polską telegazetę (TVP1, TVP2, Polsat) i zamienia ją na dane gotowe do wyświetlenia na układzie VDC
w Commodore 128 z WiC64. Wymaga PHP 8.3 z rozszerzeniami gd, curl i mbstring.

- `index.php` – podgląd w przeglądarce: obraz złożony z pakietu obok oryginału
- `strona.php?k=1&s=100&p=01` – pakiet dla C128 (`k`: 1 = TVP1, 2 = TVP2, 3 = Polsat; `s`: 100–899; `p`: podstrona)
- `php testy/test.php` – testy (bez internetu)

C128 nie zna adresów `*.test`, więc łączy się przez IP komputera: `http://<IP>/telegazeta-c128/strona.php?...`

## Program na C128

Potrzebne: C128 z 64 KB pamięci VDC, monitor 80-kolumnowy (RGBI) i WiC64 z nowym firmware (2.x).
Dyskietka: `c128/build/telegazeta.d64`. W trybie 128 wpisz `RUN"TELEGAZETA"` i przełącz monitor na 80 kolumn.
Na drugim monitorze (40 kolumn, VIC) widać listę klawiszy i adres konwertera. Na czas pobierania i rysowania strony
ten obraz gaśnie, bo C128 pracuje wtedy z prędkością 2 MHz.

| Klawisz | Działanie |
|---|---|
| 0–9 | numer strony (100–899) |
| kursor w lewo, w prawo | poprzednia, następna strona |
| + − albo kursor w dół, w górę | podstrony |
| HOME | strona 100 |
| R, RETURN | pobierz ponownie |
| K | następny kanał |
| F2, F4, F6 | TVP1, TVP2, Polsat |
| F1, F3, F5, F7 | kolorowe przyciski z dolnego wiersza strony, od lewej |
| H | pomoc |
| A | adres konwertera (zapisywany na dyskietce w pliku `ADRES`) |
| X | koniec (reset C128) |

Komunikaty: „Brak WiC64” – moduł nie odpowiada; „Błąd połączenia” – WiC64 nie dostał strony (wyłączony Apache,
zły adres, zapora Windows); „Brak odpowiedzi” – minął czas; „Zły adres serwera” – odpowiedziało coś innego niż `strona.php`.

Budowanie: `php c128/buduj.php http://<IP>/telegazeta-c128`. Używa 64tass i c1541 (z VICE); ścieżki można podać
w zmiennych środowiskowych `TASS` i `C1541`. Uwaga: budowanie tworzy dyskietkę od nowa.

Obsługa WiC64 i ustawienia VDC są napisane na podstawie projektów teletext-c128 i wic64-library.

## Pakiet (zawsze 6656 bajtów, HTTP 200)

| Bajt | Długość | Zawartość |
|---|---|---|
| 0 | 960 | kody znaków, 24 wiersze × 40 kolumn |
| 960 | 2 | `TG` |
| 962 | 1 | wersja formatu (1) |
| 963 | 1 | status: 0 = strona, 1 = brak strony, 2 = błąd pobierania (przy 1 i 2 pakiet zawiera planszę z komunikatem) |
| 964 | 1 | kanał (`1`–`3`) |
| 965 | 3 | numer strony |
| 968 | 3 | poprzednia strona (spacje = brak) |
| 971 | 3 | następna strona (spacje = brak) |
| 974 | 4 × 3 | strony pod kolorowymi przyciskami, od lewej (spacje = brak) |
| 1000 | 1 | podstrona (liczba) |
| 1001 | 1 | liczba podstron |
| 1002 | 5 | godzina pobrania, np. `17:25` |
| 1024 | 960 | atrybuty: starsze 4 bity = kolor znaku, młodsze = kolor tła (RGBI) |
| 2048 | 4608 | zestaw 256 znaków 16×9: po 18 bajtów, 0 = piksel w kolorze znaku |

Pozostałe bajty są zerami. Znaki i atrybuty leżą pod tymi samymi przesunięciami (0 i 1024) co w oryginalnym programie.

Zestaw jest inny dla każdej strony i trzeba go wgrać do VDC przed jej narysowaniem. Zawiera polskie litery, grafikę
oraz części liter o podwójnej wysokości i szerokości. Pierwszy wzór to kod 32, ostatni to kod 31, tak jak w pliku
`TXTCHARSET3.VDC`. Cyfry, wielkie litery, spacja i `. / : + -` są zawsze pod kodami ASCII (na pasek stanu).

## Pochodzenie

`dane/czcionka-ascii.bin` pochodzi z projektu [teletext-c128](https://github.com/The8BitTheory/teletext-c128)
(licencja w `dane/LICENCJA-teletext-c128.txt`). Treść telegazet należy do nadawców. Strony są trzymane w `cache/`
przez 60 sekund, żeby nie obciążać ich serwerów.
