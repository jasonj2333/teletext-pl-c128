<?php

declare(strict_types=1);

namespace Telegazeta;

/** Pobiera strony telegazety (PNG + HTM) z serwerów nadawców i trzyma je chwilę w cache. */
final class Zrodlo
{
    public const KANALY = [
        '1' => ['nazwa' => 'TVP1', 'url' => 'https://telegazeta.pl/sync/ncexp/TG1/'],
        '2' => ['nazwa' => 'TVP2', 'url' => 'https://telegazeta.pl/sync/ncexp/TG2/'],
        '3' => ['nazwa' => 'Polsat', 'url' => 'http://gazetatvpolsat.pl/'],
        '4' => ['nazwa' => 'TVP Sport', 'url' => 'https://telegazeta.pl/sync/ncexp/SPO/'],
        '5' => ['nazwa' => 'TVP3', 'url' => 'https://telegazeta.pl/sync/ncexp/OTV/'],
        '6' => ['nazwa' => 'TVP Kultura', 'url' => 'https://telegazeta.pl/sync/ncexp/KUL/'],
        '7' => ['nazwa' => 'TVP Historia', 'url' => 'https://telegazeta.pl/sync/ncexp/HIS/'],
        '8' => ['nazwa' => 'TVP Polonia', 'url' => 'https://telegazeta.pl/sync/ncexp/SAT/'],
        '9' => ['nazwa' => 'Moja TG', 'url' => ''], // własne strony z katalogu strony/ (klasa Wlasna)
    ];

    /** Najstarsza kopia strony (w sekundach), jaką wolno pokazać, gdy nadawca nie odpowiada. */
    public const MAKS_WIEK = 3600;

    public function __construct(private string $cache, private int $ttl = 60)
    {
    }

    /**
     * @return array{status:int, png:string, htm:string} status: 0 = jest, 1 = brak strony, 2 = błąd połączenia
     */
    public function pobierz(string $kanal, int $strona, int $podstrona): array
    {
        $plik = sprintf('%s/%s-%03d-%02d.dat', $this->cache, $kanal, $strona, $podstrona);
        $stare = is_file($plik) ? @unserialize((string) file_get_contents($plik), ['allowed_classes' => false]) : false;
        $wiek = is_array($stare) ? time() - (int) filemtime($plik) : PHP_INT_MAX;
        if ($wiek < $this->ttl) {
            return $stare;
        }

        $adres = sprintf('%s%d00/%03d_%04d', self::KANALY[$kanal]['url'], intdiv($strona, 100), $strona, $podstrona);
        [$png, $htm] = $this->pobierzRownolegle([$adres . '.png', $adres . '.htm']);

        if ($png['kod'] === 200 && str_starts_with($png['tresc'], "\x89PNG")) {
            $wynik = ['status' => 0, 'png' => $png['tresc'], 'htm' => $htm['kod'] === 200 ? $htm['tresc'] : ''];
        } elseif (in_array($png['kod'], [403, 404], true)) {
            $wynik = ['status' => 1, 'png' => '', 'htm' => ''];
        } else {
            // Awaria sieci: lepsza nieco starsza strona niż żadna, ale nie starsza niż godzina. Błędu nie zapisujemy.
            return $wiek <= self::MAKS_WIEK ? $stare : ['status' => 2, 'png' => '', 'htm' => ''];
        }

        file_put_contents($plik, serialize($wynik), LOCK_EX);
        if (random_int(1, 100) === 1) {
            foreach (glob($this->cache . '/*.dat') ?: [] as $f) {
                if (@filemtime($f) < time() - 86400) {
                    @unlink($f);
                }
            }
        }

        return $wynik;
    }

    /** @return array{podstron:int, poprzednia:int, nastepna:int, przyciski:list<int>} */
    public static function nawigacja(string $htm, int $strona, int $podstrona): array
    {
        $podstron = $podstrona;
        preg_match_all('~href="(?:\.\./\d+/)?' . $strona . '_(\d{4})\.htm"~', $htm, $m);
        foreach ($m[1] as $n) {
            $podstron = max($podstron, (int) $n);
        }

        $link = static fn (string $etykieta): int => preg_match(
            '~href="(?:\.\./\d+/)?(\d{3})_\d{4}\.htm">(?:' . $etykieta . ')</a>~', $htm, $x
        ) ? (int) $x[1] : 0;

        // Ostatni wiersz obrazka (y = 322) to kolorowe przyciski pilota.
        preg_match_all('~coords="(\d+),322,[^"]*" href="(?:\.\./\d+/)?(\d{3})_~', $htm, $m, PREG_SET_ORDER);
        usort($m, static fn ($a, $b) => (int) $a[1] <=> (int) $b[1]);

        return [
            'podstron' => min($podstron, 99),
            'poprzednia' => $link('pp|previous'),
            'nastepna' => $link('np|next'),
            'przyciski' => array_slice(array_map(static fn ($x) => (int) $x[2], $m), 0, 4),
        ];
    }

    /** @return list<array{kod:int, tresc:string}> */
    private function pobierzRownolegle(array $adresy): array
    {
        $multi = curl_multi_init();
        $uchwyty = [];
        foreach ($adresy as $adres) {
            $c = curl_init($adres);
            curl_setopt_array($c, [
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_FOLLOWLOCATION => true,
                CURLOPT_MAXREDIRS => 3,
                CURLOPT_CONNECTTIMEOUT => 3,
                CURLOPT_TIMEOUT => 4, // WiC64 czeka domyślnie ok. 5 s
            ]);
            curl_multi_add_handle($multi, $c);
            $uchwyty[] = $c;
        }
        do {
            curl_multi_exec($multi, $dziala);
            if ($dziala) {
                curl_multi_select($multi, 0.1);
            }
        } while ($dziala);

        $wynik = [];
        foreach ($uchwyty as $c) {
            $wynik[] = ['kod' => (int) curl_getinfo($c, CURLINFO_HTTP_CODE), 'tresc' => (string) curl_multi_getcontent($c)];
        }

        return $wynik;
    }
}
