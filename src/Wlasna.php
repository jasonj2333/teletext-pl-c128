<?php

declare(strict_types=1);

namespace Telegazeta;

/** Własne strony z plików tekstowych strony/NNN.txt. Opis znaczników jest w README.md. */
final class Wlasna
{
    private const KOLORY = [
        'czarny' => 0x000000, 'czerwony' => 0xFF0000, 'zielony' => 0x00FF00, 'zolty' => 0xFFFF00,
        'niebieski' => 0x0000FF, 'fioletowy' => 0xFF00FF, 'blekitny' => 0x00FFFF, 'bialy' => 0xFFFFFF,
    ];

    /** Kolory przycisków pilota w ostatnim wierszu, od lewej */
    private const PRZYCISKI = ['czerwony', 'zielony', 'zolty', 'blekitny'];

    public function __construct(private string $katalog)
    {
    }

    /**
     * @return ?array{siatka:array, podstron:int, poprzednia:int, nastepna:int, przyciski:list<int>, uwagi:list<string>}
     *         null = nie ma takiej strony; uwagi = co się nie zmieściło
     */
    public function strona(int $strona, int $podstrona): ?array
    {
        $tresc = @file_get_contents("$this->katalog/$strona.txt");
        if ($tresc === false) {
            return null;
        }
        if (! mb_check_encoding($tresc, 'UTF-8')) {
            $tresc = (string) @iconv('CP1250', 'UTF-8//IGNORE', $tresc); // stary Notatnik
        }
        $linie = preg_split('/\r\n|\r|\n/', rtrim(preg_replace('/^\x{FEFF}/u', '', $tresc)));

        $podstrony = [[]];
        $przyciski = [];
        foreach ($linie as $linia) {
            if (preg_match('/^przyciski:(.*)$/', $linia, $m)) {
                preg_match_all('/([1-8]\d\d)\s*([^,]*)/u', $m[1], $przyciski, PREG_SET_ORDER);
                $przyciski = array_slice($przyciski, 0, 4);
            } elseif (rtrim($linia) === '---') {
                $podstrony[] = [];
            } else {
                $podstrony[array_key_last($podstrony)][] = $linia;
            }
        }
        if (! isset($podstrony[$podstrona - 1])) {
            return null;
        }

        [$siatka, $uwagi] = self::siatka($podstrony[$podstrona - 1], $przyciski);
        $numery = $this->numery();
        $nr = (int) array_search($strona, $numery, true);

        return [
            'siatka' => $siatka,
            'podstron' => min(count($podstrony), 99),
            'poprzednia' => $numery[$nr - 1] ?? $numery[count($numery) - 1],
            'nastepna' => $numery[$nr + 1] ?? $numery[0],
            'przyciski' => array_map(static fn ($p) => (int) $p[1], $przyciski),
            'uwagi' => $uwagi,
        ];
    }

    /** Numery istniejących stron, rosnąco. @return list<int> */
    public function numery(): array
    {
        $numery = [];
        foreach (scandir($this->katalog) ?: [] as $plik) {
            if (preg_match('/^([1-8]\d\d)\.txt$/D', $plik, $m)) {
                $numery[] = (int) $m[1];
            }
        }
        sort($numery);

        return $numery;
    }

    /** @return array{0:array, 1:list<string>} */
    private static function siatka(array $linie, array $przyciski): array
    {
        $puste = ['typ' => 'Z', 'wartosc' => ' ', 'czesc' => 'N', 'znak' => 0xFFFFFF, 'tlo' => 0x000000];
        $siatka = array_fill(0, 24, array_fill(0, 40, $puste));
        $uwagi = [];
        $dostepne = $przyciski ? 23 : 24;

        while ($linie && trim((string) end($linie)) === '') {
            array_pop($linie);
        }
        $w = 0;
        for ($i = 0; $i < count($linie); $i++) {
            if (str_starts_with($linie[$i], '|')) {
                // Trzy kolejne wiersze pikseli tworzą jeden wiersz grafiki.
                $piksele = [substr($linie[$i], 1)];
                while (count($piksele) < 3 && str_starts_with($linie[$i + 1] ?? '', '|')) {
                    $piksele[] = substr($linie[++$i], 1);
                }
                $wiersze = [self::grafika($piksele, $puste)];
            } else {
                [$wiersze, $szerokosc] = self::tekst($linie[$i], $puste);
                if ($szerokosc > 40) {
                    $uwagi[] = "Za długi wiersz ($szerokosc znaków): " . $linie[$i];
                }
            }
            foreach ($wiersze as $wiersz) {
                if ($w < $dostepne) {
                    $siatka[$w] = $wiersz;
                }
                $w++;
            }
        }
        if ($w > $dostepne) {
            $uwagi[] = "Za dużo wierszy: $w, mieści się $dostepne";
        }

        if ($przyciski) {
            $linia = '';
            foreach ($przyciski as $n => [, , $nazwa]) {
                $nazwa = trim($nazwa);
                if (mb_strlen($nazwa) > 9) {
                    $uwagi[] = "Za długa nazwa przycisku (najwyżej 9 znaków): $nazwa";
                }
                $linia .= '{' . ($n * 10 + 1) . '}{' . self::PRZYCISKI[$n] . '}' . mb_substr($nazwa, 0, 9);
            }
            $siatka[23] = self::tekst($linia, $puste)[0][0];
        }

        return [$siatka, $uwagi];
    }

    /** @return array{0:list<array>, 1:int} jeden albo dwa wiersze pól i potrzebna szerokość */
    private static function tekst(string $linia, array $puste): array
    {
        $kolory = implode('|', array_keys(self::KOLORY));
        $czesci = preg_split("/(\\{(?:(?:tlo )?(?:$kolory)|wysokie|duze|srodek|\\d{1,2})\\})/", rtrim($linia), -1, PREG_SPLIT_DELIM_CAPTURE);
        $jest = static fn (string $z): bool => in_array("{{$z}}", $czesci, true);
        $mx = $jest('duze') ? 2 : 1;
        $my = $mx === 2 || $jest('wysokie') ? 2 : 1;

        $k = 0;
        if ($jest('srodek')) {
            $dlugosc = 0;
            foreach ($czesci as $n => $c) {
                $dlugosc += $n % 2 ? 0 : mb_strlen($c) * $mx;
            }
            $k = max(0, intdiv(40 - $dlugosc, 2));
        }

        $wiersze = array_fill(0, $my, array_fill(0, 40, $puste));
        $znak = 0xFFFFFF;
        $szerokosc = 0;
        foreach ($czesci as $n => $c) {
            if ($n % 2) {
                $c = substr($c, 1, -1);
                if (ctype_digit($c)) {
                    $k = max(0, (int) $c - 1);
                } elseif (str_starts_with($c, 'tlo ')) {
                    // Jak w telegazecie: tło sięga do końca wiersza albo do następnej zmiany.
                    foreach ($wiersze as &$wiersz) {
                        for ($x = $k; $x < 40; $x++) {
                            $wiersz[$x]['tlo'] = self::KOLORY[substr($c, 4)];
                        }
                    }
                    unset($wiersz);
                } else {
                    $znak = self::KOLORY[$c] ?? $znak;
                }
                continue;
            }
            foreach (mb_str_split(strtr($c, ["\t" => ' '])) as $litera) {
                for ($y = 0; $y < $my; $y++) {
                    for ($x = 0; $x < $mx; $x++) {
                        if ($k + $x < 40) {
                            $czesc = match (true) {
                                $litera === ' ' || $my === 1 => 'N',
                                $mx === 1 => ['Hg', 'Hd'][$y],
                                default => [['Dgl', 'Dgp'], ['Ddl', 'Ddp']][$y][$x],
                            };
                            $wiersze[$y][$k + $x] = ['wartosc' => $litera, 'czesc' => $czesc, 'znak' => $znak] + $wiersze[$y][$k + $x];
                        }
                    }
                }
                $k += $mx;
                $szerokosc = max($szerokosc, $k);
            }
        }

        return [$wiersze, $szerokosc];
    }

    /** Do trzech wierszy po 80 pikseli: cyfra 1-7 = kolor z tablicy KOLORY, inny znak = puste. */
    private static function grafika(array $piksele, array $puste): array
    {
        $rgb = array_values(self::KOLORY);
        $wiersz = array_fill(0, 40, $puste);
        for ($k = 0; $k < 40; $k++) {
            $bity = 0;
            foreach ($piksele as $y => $rzad) {
                for ($x = 0; $x < 2; $x++) {
                    $p = $rzad[$k * 2 + $x] ?? '.';
                    if ($p >= '1' && $p <= '7') {
                        $bity |= 1 << ($y * 2 + $x);
                        $wiersz[$k]['znak'] = $rgb[(int) $p]; // jedno pole ma jeden kolor
                    }
                }
            }
            if ($bity) {
                $wiersz[$k] = ['typ' => 'M', 'wartosc' => $bity] + $wiersz[$k];
            }
        }

        return $wiersz;
    }
}
