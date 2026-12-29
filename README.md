# Telegazeta C128 – konwerter

> Projekt powstał na podstawie [teletext-c128](https://github.com/The8BitTheory/teletext-c128), przeglądarki
> niemieckiego ARD-Text na C128, której autorem jest The8BitTheory (Martin Goodwell). Szczegóły: [Pochodzenie](#pochodzenie).

Pobiera polską telegazetę (TVP1, TVP2, TVP3, TVP Sport, Kultura, Historia, Polonia i Polsat) oraz [własne strony](#własne-strony) i zamienia je na dane gotowe do wyświetlenia na układzie VDC
w Commodore 128 z WiC64, Ultimate II+ albo TeensyROM. Wymaga PHP 8.3 z rozszerzeniami gd, curl i mbstring.

- `index.php` – podgląd w przeglądarce: obraz złożony z pakietu obok oryginału
- `strona.php?k=1&s=100&p=01` – pakiet dla C128 (`k`: 1 = TVP1, 2 = TVP2, 3 = Polsat, 4 = TVP Sport,
  5 = TVP3, 6 = TVP Kultura, 7 = TVP Historia, 8 = TVP Polonia, 9 = własne strony; `s`: 100–899; `p`: podstrona)
- to samo z `&f=64` – [pakiet dla C64](#pakiet-dla-c64)
- `php testy/test.php` – testy (bez internetu)

C128 nie zna adresów `*.test`, więc łączy się przez IP komputera: `http://<IP>/telegazeta-c128/strona.php?...`

## Program na C128

Potrzebne: C128 z 64 KB pamięci VDC, monitor 80-kolumnowy (RGBI) oraz WiC64 z nowym firmware (2.x),
Ultimate II+ albo TeensyROM podłączone do sieci.

- `telegazeta.d64` – dyskietka dla WiC64 i Ultimate II+
- `telegazeta-teensy.prg` – osobny plik dla [TeensyROM](#teensyrom)
- `telegazeta-wszystkie.d64` – oba programy na jednej dyskietce, ze wspólnym adresem: `TELEGAZETA` i `TELEGAZETA-TR` (TeensyROM)

Po włożeniu dyskietki w trybie 128 wpisz `RUN"TELEGAZETA"` i przełącz monitor na 80 kolumn.
Wszystkie pliki mają wpisany adres z sieci autora, więc uruchom własny konwerter i podaj jego adres klawiszem A.
Na drugim monitorze (40 kolumn, VIC) widać listę klawiszy i adres konwertera. Na czas pobierania i rysowania strony
ten obraz gaśnie, bo C128 pracuje wtedy z prędkością 2 MHz.

| Klawisz | Działanie |
|---|---|
| 0–9 | numer strony (100–899) |
| kursor w lewo, w prawo | poprzednia, następna strona |
| + − albo kursor w dół, w górę | podstrony |
| HOME | strona 100 |
| R, RETURN | pobierz ponownie |
| K, Shift+K | następny, poprzedni kanał |
| F2, F4, F6, F8 | TVP1, TVP2, Polsat, TVP Sport |
| Shift+5, 6, 7, 8 | TVP3, TVP Kultura, TVP Historia, TVP Polonia (Shift+1–4 to kanały z F2–F8) |
| Shift+9 | Moja TG, czyli [własne strony](#własne-strony) |
| F1, F3, F5, F7 | kolorowe przyciski z dolnego wiersza strony, od lewej |
| H | pomoc |
| A | adres konwertera (zapisywany na dyskietce w pliku `ADRES`) |
| U | WiC64 / Ultimate II+ (nie ma go w wersji dla TeensyROM) |
| X | koniec (reset C128) |

### Ultimate II+

1. W ustawieniach karty włącz **Command Interface** i zapisz ustawienia.
2. Dyskietkę włóż opcją **Mount Disk**. **Run Disk** przełącza C128 w tryb 64.
3. W trybie 128 wpisz `RUN"TELEGAZETA"`.

Na starcie program szuka WiC64, a gdy go nie znajdzie, sam wybiera Ultimate. Wybór klawiszem U działa do wyjścia
z programu. Przez Ultimate adres konwertera musi zaczynać się od `http://`.

Gdy coś nie działa, `php c128/buduj-test-ultimate.php http://<IP>/telegazeta-c128` tworzy dyskietkę
`c128/build/test-ultimate.d64`. Program `TEST` sprawdza po kolei kartę, sieć i pobranie strony.

### TeensyROM

Sprawdzone na TeensyROM (bez plusa) z firmware 0.9.1. Starsze firmware uruchamia pliki PRG tylko w trybie 64.

1. W ustawieniach karty ustaw Special IO na **Swift-Turbo/Modem**.
2. Wgraj `telegazeta-teensy.prg` na kartę SD albo pendrive i uruchom z menu karty. C128 sam przejdzie w tryb 128.

Można też uruchomić program z dyskietki `telegazeta-wszystkie.d64`: po ustawieniu Special IO wybierz w menu karty
**Utilities → Exit to C128 BASIC** i wpisz `RUN"TELEGAZETA-TR"`. Nie wychodź klawiszem F2, bo wyłącza on kartę.

Adres konwertera musi zaczynać się od `http://`. Zmieniony klawiszem A zapisuje się na dyskietce, a bez stacji dysków
(komunikat „Bez zapisu”) działa do wyjścia z programu. Na stałe można go wpisać przy [budowaniu](#budowanie).

Gdy coś nie działa, `php c128/buduj-test-teensy.php http://<IP>/telegazeta-c128` tworzy `c128/build/test-teensy.prg`,
który sprawdza po kolei modem karty, sieć i pobranie strony.

### Nagranie na prawdziwą dyskietkę

Z Ultimate II+ wystarczy BASIC C128: wirtualna stacja karty jest źródłem, a prawdziwa celem.

1. W ustawieniach Ultimate zmień numer wirtualnej stacji (Drive A) na 9. Prawdziwa stacja zostaje jako 8.
2. Zamontuj `telegazeta-wszystkie.d64` (Mount Disk, nie Run Disk) i włóż dyskietkę do prawdziwej stacji.
3. W trybie 128 wpisuj po jednym wierszu. `HEADER` formatuje dyskietkę i **kasuje z niej wszystko**; pytanie potwierdź
   klawiszem Y. Na sformatowanej dyskietce z wolnym miejscem można go pominąć.

```
HEADER"TELEGAZETA",I01,U8
DLOAD"TELEGAZETA",U9
DSAVE"TELEGAZETA",U8
DLOAD"TELEGAZETA-TR",U9
DSAVE"TELEGAZETA-TR",U8
BLOAD"ADRES",B0,U9
BSAVE"ADRES",B0,U8,P16384 TO P16464
CATALOG U8
```

Pliku `ADRES` nie trzeba kopiować: program utworzy go po zmianie adresu klawiszem A.

### Komunikaty

„Brak WiC64” – moduł nie odpowiada; „Brak Ultimate” – nie ma karty albo Command Interface jest wyłączony;
„Brak modemu karty” – nie ma TeensyROM albo Special IO jest ustawione inaczej;
„Tylko http://” – adres nie nadaje się dla Ultimate i TeensyROM; „Błąd połączenia” – moduł nie dostał strony (wyłączony Apache,
zły adres, zapora Windows); „Brak odpowiedzi” – minął czas; „Zły adres serwera” – odpowiedziało coś innego niż `strona.php`.

### Budowanie

`php c128/buduj.php http://<IP>/telegazeta-c128`. Tworzy w `c128/build` dyskietki `telegazeta.d64`
i `telegazeta-wszystkie.d64` oraz plik `telegazeta-teensy.prg`. Używa 64tass i c1541 (z VICE); ścieżki można podać
w zmiennych środowiskowych `TASS` i `C1541`. Uwaga: budowanie tworzy dyskietki od nowa.

## Program na C64

`telegazeta-c64.d64` pokazuje tylko [własne strony](#własne-strony) (kanał 9), na zwykłym ekranie C64 w 40 kolumnach.
Potrzebne: Ultimate 64, C64 Ultimate albo Ultimate II+ z siecią i włączonym **Command Interface**. Działa też w trybie 64 na C128.

Dyskietkę można uruchomić opcją **Run Disk** albo wpisać `LOAD"TELEGAZETA64",8` i `RUN`. Klawisze są takie jak na C128:
0–9, kursory, + −, HOME, R, F1/F3/F5/F7, H (pomoc), A (adres konwertera, zapisywany w pliku `ADRES`), X (reset).
Komunikat „Stary konwerter” oznacza, że na serwerze nie ma jeszcze plików z obsługą `f=64`.

Budowanie: `php c64/buduj.php http://<IP>/telegazeta-c128` tworzy `c64/build/telegazeta-c64.d64`. Obsługa karty i pliku
z adresem jest wspólna z programem na C128 (`c128/ultimate.asm`, `c128/adres.asm`).

## Własne strony

Kanał 9 („Moja TG”) pokazuje pliki tekstowe z katalogu `strony/`. Nazwa pliku to numer strony, np. `100.txt` (100–899),
kodowanie UTF-8. Wystarczy dodać albo zmienić plik, a potem nacisnąć R na C128. Strona ma 24 wiersze po 40 znaków.
Podgląd: `index.php?k=9&s=100`; wypisuje też, co się nie zmieściło. Strony 100–240 to gotowy przykład.
Nową stronę dopisz też do indeksu (`101.txt`); test sprawdza, czy są w nim wszystkie.

| Zapis | Działanie |
|---|---|
| `{zolty}` | kolor tekstu: `czarny`, `czerwony`, `zielony`, `zolty`, `niebieski`, `fioletowy`, `blekitny`, `bialy` |
| `{tlo niebieski}` | kolor tła do końca wiersza albo do następnej zmiany |
| `{wysokie}`, `{duze}` | cały wiersz podwójnej wysokości albo podwójnego rozmiaru (zajmuje dwa wiersze) |
| `{srodek}` | wiersz wyśrodkowany |
| `{15}` | dalszy ciąg od kolumny 15 (1–40) |
| `---` | w osobnym wierszu: początek następnej podstrony |
| `przyciski: 110 Kanał, 120 Projekt` | w osobnym wierszu: do czterech kolorowych przycisków na dole strony, nazwy do 9 znaków |
| `\|11..22` | wiersz grafiki, do 80 pikseli: 1 czerwony, 2 zielony, 3 żółty, 4 niebieski, 5 fioletowy, 6 błękitny, 7 biały, kropka = puste |

Kolory obowiązują do końca wiersza. Trzy kolejne wiersze grafiki tworzą jeden wiersz strony, a każde pole 2×3 piksele
ma jeden kolor. Poprzednia i następna strona to sąsiednie pliki.

## Pakiet (zawsze 6656 bajtów, HTTP 200)

| Bajt | Długość | Zawartość |
|---|---|---|
| 0 | 960 | kody znaków, 24 wiersze × 40 kolumn |
| 960 | 2 | `TG` |
| 962 | 1 | wersja formatu (1) |
| 963 | 1 | status: 0 = strona, 1 = brak strony, 2 = błąd pobierania (przy 1 i 2 pakiet zawiera planszę z komunikatem) |
| 964 | 1 | kanał (`1`–`9`) |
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

## Pakiet dla C64

`strona.php?...&f=64` zwraca zawsze 9280 bajtów: gotowy obraz hires, który program tylko pokazuje.

| Bajt | Długość | Zawartość |
|---|---|---|
| 0 | 64 | nagłówek jak w bajtach 960–1023 pakietu dla C128, ale z wersją formatu 2 |
| 64 | 7680 | obraz: 24 wiersze × 40 pól po 8 bajtów, 1 = piksel w kolorze znaku |
| 7744 | 512 | zera (miejsce na pasek stanu) |
| 8256 | 960 | kolory pól: starsze 4 bity = znak, młodsze = tło (numery kolorów C64) |
| 9216 | 64 | zera |

## Pochodzenie

**[teletext-c128](https://github.com/The8BitTheory/teletext-c128)** – The8BitTheory (Martin Goodwell), 2025.
Stamtąd pochodzą:

- pomysł i sposób działania przeglądarki telegazety na VDC i WiC64,
- czcionka 16×9 w `dane/czcionka-ascii.bin` (znaki ASCII, bez zmian; polskie litery są dorysowane na jej podstawie),
- ustawienia rejestrów VDC i przypisanie kolorów,
- układ zestawu znaków i położenie danych strony (przesunięcia 0, 1000, 1001 i 1024).

**[wic64-library](https://github.com/WiC64-Team/wic64-library)** – Henning Liebenau, 2023.
Na jej podstawie napisana jest obsługa protokołu WiC64 w `c128/telegazeta.asm`.

Kształty liter 8×8 dla C64 są według [font8x8](https://github.com/dhepper/font8x8) (Daniel Hepper, domena publiczna);
polskie litery są dorysowane.

Obsługa Ultimate II+ jest napisana według dokumentacji i źródeł projektów
[1541ultimate](https://github.com/GideonZ/1541ultimate) (Gideon Zweijtzer)
i [ultimateii-dos-lib](https://github.com/xlar54/ultimateii-dos-lib) (Scott Hutter, Francesco Sblendorio).

Obsługa TeensyROM jest napisana według dokumentacji i źródeł projektu
[TeensyROM](https://github.com/SensoriumEmbedded/TeensyROM) (Travis Smith, licencja MIT).

Projekty teletext-c128 i wic64-library są na licencji BSD 2-Clause. Jej pełny tekst jest w `dane/LICENCJA-teletext-c128.txt`; dołącz go również
wtedy, gdy udostępniasz samą dyskietkę D64.

Konwerter PHP i program na C128 (64tass) zostały napisane od nowa dla polskiej telegazety, z pomocą Claude Code.

Projekt nie jest związany z TVP ani Polsatem. Treść telegazet należy do nadawców i nie jest częścią tego repozytorium.
Strony są trzymane w `cache/` przez 60 sekund, żeby nie obciążać ich serwerów.

## Licencja

Kod tego projektu jest na licencji BSD 2-Clause (plik `LICENSE`). Elementy z projektów wymienionych w sekcji
[Pochodzenie](#pochodzenie) pozostają własnością ich autorów, na licencji z pliku `dane/LICENCJA-teletext-c128.txt`.
Licencja nie obejmuje treści telegazet.
