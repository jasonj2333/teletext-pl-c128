<?php

declare(strict_types=1);

// Uruchomienie: php testy/test.php  (bez internetu: strona testowa powstaje z tablicy znaków)
if (PHP_SAPI !== 'cli') {
    exit;
}
require __DIR__ . '/../src/Telegazeta.php';
require __DIR__ . '/../src/Podglad.php';

use Telegazeta\{Czcionka, Czcionka64, Pakiet, Pakiet64, Podglad, Rozpoznawanie, Telegazeta, Wlasna, Zrodlo};

$bledy = 0;
function sprawdz(string $opis, mixed $jest, mixed $ma): void
{
    global $bledy;
    $ok = $jest === $ma;
    $bledy += $ok ? 0 : 1;
    echo $ok ? 'OK   ' : 'BŁĄD ', $opis, $ok ? '' : ' – jest ' . var_export($jest, true) . ', ma być ' . var_export($ma, true), "\n";
}

/** Rysuje tekst na obrazku 480x336 wzorami z telegazety. */
function rysuj(GdImage $im, int $w, int $k, string $tekst, int $kolor, int $mx = 1, int $my = 1): void
{
    $znaki = require __DIR__ . '/../dane/znaki.php';
    foreach (mb_str_split($tekst) as $n => $znak) {
        foreach ($znak === ' ' ? [] : str_split($znaki[$znak], 3) as $y => $hex) {
            for ($x = 0; $x < 12; $x++) {
                if (hexdec($hex) >> (11 - $x) & 1) {
                    $px = ($k + $n * $mx) * 12 + $x * $mx;
                    $py = $w * 14 + $y * $my;
                    imagefilledrectangle($im, $px, $py, $px + $mx - 1, $py + $my - 1, $kolor);
                }
            }
        }
    }
}

$im = imagecreatetruecolor(480, 336);
rysuj($im, 0, 0, 'ZAŻÓŁĆ GĘŚLĄ JAŹŃ', 0xFFFFFF);
rysuj($im, 1, 0, 'zażółć gęślą jaźń 0123456789', 0xFFFF00);
rysuj($im, 3, 0, 'KURACJA NA PĘCHERZ', 0x00FFFF, 1, 2);
rysuj($im, 6, 0, 'Sondy', 0xFF0000, 2, 1);
rysuj($im, 8, 0, '541', 0x00FF00, 2, 2);
imagefilledrectangle($im, 0, 140, 479, 153, 0x0000FF);
rysuj($im, 10, 2, 'Kraj', 0xFFFFFF);
ob_start();
imagepng($im);
$png = ob_get_clean();

$htm = '<area shape="rect" coords="180,322,275,336" href="112_0001.htm"><area shape="rect" coords="48,322,95,336" href="../200/200_0001.htm">'
    . '<a href="109_0001.htm">pp</a><a href="111_0001.htm">np</a> 1, <a href="110_0002.htm">2</a>, <a href="110_0003.htm">3</a>';
$w = Telegazeta::przetworz(['status' => 0, 'png' => $png, 'htm' => $htm], '1', 110, 1);
$t = $w['tekst'];
$p = $w['pakiet'];

sprawdz('wielkie polskie litery', $t[0], 'ZAŻÓŁĆ GĘŚLĄ JAŹŃ');
sprawdz('małe polskie litery', $t[1], 'zażółć gęślą jaźń 0123456789');
sprawdz('podwójna wysokość (R, a nie P)', $t[3], 'KURACJA NA PĘCHERZ');
sprawdz('podwójna szerokość', $t[6], 'Sondy');
sprawdz('podwójny rozmiar', $t[8], '541');
sprawdz('tekst na kolorowym tle', $t[10], '  Kraj');

sprawdz('rozmiar pakietu', strlen($p), Pakiet::ROZMIAR);
sprawdz('nagłówek', substr($p, 960, 26), "TG\x01\x00" . '1110109111200112      ');
sprawdz('podstrona i liczba podstron', [ord($p[1000]), ord($p[1001])], [1, 3]);
sprawdz('kod ASCII litery Z', ord($p[0]), 90);
sprawdz('atrybut: biały na niebieskim', ord($p[Pakiet::ATRYBUTY + 10 * 40 + 2]), 0xF2);
$font = file_get_contents(__DIR__ . '/../dane/czcionka-ascii.bin');
sprawdz('wzór litery A w zestawie jak w oryginale', substr($p, Pakiet::ZESTAW + 33 * 18, 18), substr($font, 33 * 18, 18));
sprawdz('podgląd: tło wiersza 10 jest niebieskie', imagecolorat(Podglad::obraz($p), 0, 90), 0x0000FF);

$brak = Telegazeta::przetworz(['status' => 1, 'png' => '', 'htm' => ''], '3', 199, 1);
sprawdz('brak strony: status i rozmiar', [ord($brak['pakiet'][963]), strlen($brak['pakiet'])], [1, Pakiet::ROZMIAR]);
$zly = Telegazeta::przetworz(['status' => 0, 'png' => 'śmieci', 'htm' => ''], '1', 100, 1);
sprawdz('uszkodzony obrazek: status 2', ord($zly['pakiet'][963]), 2);

sprawdz('parametry poprawne', Telegazeta::parametry(['k' => '3', 's' => '250', 'p' => '07']), ['3', 250, 7]);
sprawdz('kanał TVP Sport', Telegazeta::parametry(['k' => '4', 's' => '265', 'p' => '2']), ['4', 265, 2]);
sprawdz('kanał TVP Polonia', Telegazeta::parametry(['k' => '8', 's' => '100', 'p' => '1']), ['8', 100, 1]);
sprawdz('własny kanał', Telegazeta::parametry(['k' => '9', 's' => '120', 'p' => '2']), ['9', 120, 2]);
sprawdz('nieznany kanał: TVP1', Telegazeta::parametry(['k' => '0'])[0], '1');
sprawdz('parametry błędne', Telegazeta::parametry(['k' => '../x', 's' => '999', 'p' => ['1']]), ['1', 100, 1]);
// Awaria nadawcy: zapytania idą do nieczynnego pośrednika, więc żadne nie wyjdzie do sieci.
putenv('http_proxy=http://127.0.0.1:9');
putenv('no_proxy=');
putenv('NO_PROXY=');
$tmp = sys_get_temp_dir() . '/telegazeta-test-' . getmypid();
mkdir($tmp);
file_put_contents("$tmp/3-100-01.dat", serialize(['status' => 0, 'png' => 'kopia', 'htm' => '']));
$zrodlo = new Zrodlo($tmp);
foreach ([['świeża kopia', 10, 0], ['awaria: kopia sprzed 50 minut', 3000, 0], ['awaria: kopia sprzed 70 minut', 4200, 2]] as [$opis, $wiek, $status]) {
    touch("$tmp/3-100-01.dat", time() - $wiek);
    clearstatcache();
    sprawdz($opis, $zrodlo->pobierz('3', 100, 1)['status'], $status);
}
sprawdz('awaria bez kopii', $zrodlo->pobierz('3', 101, 1)['status'], 2);
array_map('unlink', glob("$tmp/*"));
rmdir($tmp);

// Własne strony z plików tekstowych
mkdir($tmp);
file_put_contents("$tmp/100.txt", "\u{FEFF}przyciski: 200 Dalej, 300 Żółw\r\n{tlo niebieski}{zolty}Cześć{11}{bialy}!\r\n{wysokie}Łąka\r\n{duze}{srodek}AB\r\n|1.\r\n|..\r\n|.1\r\n{nieznany}\r\n---\r\ndruga");
file_put_contents("$tmp/250.txt", str_repeat("x\n", 25) . str_repeat('y', 41));
file_put_contents("$tmp/900.txt", 'poza zakresem');
$w = Telegazeta::wlasna($tmp, 100, 1);
$p = $w['pakiet'];
sprawdz('własna: rozmiar i nagłówek', [strlen($p), substr($p, 960, 26)], [Pakiet::ROZMIAR, "TG\x01\x00" . '9100250250200300      ']);
sprawdz('własna: podstrony', [ord($p[1000]), ord($p[1001])], [1, 2]);
sprawdz('własna: tekst i kolumna', $w['tekst'][0], 'Cześć     !');
sprawdz('własna: żółty na niebieskim do końca wiersza', [ord($p[1024]), ord($p[1024 + 39])], [0xD2, 0xF2]);
sprawdz('własna: podwójna wysokość', [$w['tekst'][1], $w['tekst'][2]], ['Łąka', '']);
sprawdz('własna: podwójny rozmiar na środku', $w['tekst'][3], str_repeat(' ', 18) . 'AB');
$obraz = Podglad::obraz($p);
sprawdz('własna: grafika', [imagecolorat($obraz, 0, 45), imagecolorat($obraz, 8, 45), imagecolorat($obraz, 8, 53)], [0xFF0000, 0, 0xFF0000]);
sprawdz('własna: nieznany znacznik zostaje tekstem', $w['tekst'][6], '{nieznany}');
sprawdz('własna: przyciski', $w['tekst'][23], 'Dalej     Żółw');
sprawdz('własna: bez uwag', $w['uwagi'], []);
$p64 = Pakiet64::zbuduj($w['siatka'], $w['info']);
sprawdz('C64: rozmiar i nagłówek', [strlen($p64), substr($p64, 0, 26), ord($p64[41])], [Pakiet64::ROZMIAR, "TG\x02\x00" . '9100250250200300      ', 2]);
sprawdz('C64: kolory: żółty na niebieskim, grafika czerwona, tekst jaśniejszy', [ord($p64[Pakiet64::KOLORY]), ord($p64[Pakiet64::KOLORY + 5 * 40]), ord($p64[Pakiet64::KOLORY + 23 * 40])], [0x76, 0x20, 0xA0]);
sprawdz('C64: grafika 2x3', bin2hex(substr($p64, Pakiet64::OBRAZ + 5 * 320, 8)), 'f0f0f000000f0f0f');
$rozne = [];
foreach (mb_str_split(Czcionka64::POLSKIE . 'acelnoszACELNOSZ') as $znak) {
    $rozne[Czcionka64::znak($znak)] = true;
}
sprawdz('C64: każda polska litera ma własny wzór', count($rozne), 34);
sprawdz('C64: strona z komunikatem', strlen(Pakiet64::zbuduj($brak['siatka'], $brak['info'])), Pakiet64::ROZMIAR);
sprawdz('własna: druga podstrona', Telegazeta::wlasna($tmp, 100, 2)['tekst'][0], 'druga');
sprawdz('własna: brak podstrony i strony', [ord(Telegazeta::wlasna($tmp, 100, 3)['pakiet'][963]), ord(Telegazeta::wlasna($tmp, 101, 1)['pakiet'][963])], [1, 1]);
sprawdz('własna: uwagi o nadmiarze', count(Telegazeta::wlasna($tmp, 250, 1)['uwagi']), 2);
array_map('unlink', glob("$tmp/*"));
rmdir($tmp);
$zle = [];
$numery = (new Wlasna(__DIR__ . '/../strony'))->numery();
foreach ($numery as $nr) {
    for ($n = 1, $ile = 1; $n <= $ile; $n++) {
        $w = Telegazeta::strona('9', $nr, $n);
        $ile = ord($w['pakiet'][1001]);
        $przyciski = array_map('intval', array_filter(str_split(substr($w['pakiet'], 974, 12), 3), 'ctype_digit'));
        if ($w['uwagi'] || $w['uproszczone'] || array_diff($przyciski, $numery)) {
            $zle[] = "$nr/$n";
        }
    }
}
sprawdz('strony z katalogu strony/ mieszczą się, a przyciski prowadzą do istniejących', $zle, []);

$czcionka = new Czcionka(__DIR__ . '/../dane/czcionka-ascii.bin');
$nieznane = [];
foreach ($numery as $nr) {
    foreach (array_unique(mb_str_split(str_replace(["\r", "\n"], '', file_get_contents(__DIR__ . "/../strony/$nr.txt")))) as $znak) {
        if (! $czcionka->maZnak($znak)) {
            $nieznane[] = "$nr: $znak";
        }
    }
}
sprawdz('strony z katalogu strony/ mają tylko znaki z czcionki', $nieznane, []);
$indeks = implode(' ', Telegazeta::strona('9', 101, 1)['tekst']);
sprawdz('indeks na stronie 101 zawiera wszystkie strony', array_filter($numery, static fn ($nr) => ! str_contains($indeks, "$nr ")), []);
sprawdz('nawigacja Polsatu', Zrodlo::nawigacja('<a href="../200/200_0001.htm">next</a>', 199, 1)['nastepna'], 200);

echo $bledy ? "\nBłędów: $bledy\n" : "\nWszystkie testy przeszły.\n";
exit($bledy ? 1 : 0);
