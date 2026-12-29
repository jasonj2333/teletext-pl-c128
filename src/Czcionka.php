<?php

declare(strict_types=1);

namespace Telegazeta;

/** Wzory 16x9 pikseli dla VDC (1 = kolor znaku). */
final class Czcionka
{
    /** Polska litera => [litera bazowa, dodatek] */
    private const POLSKIE = [
        'ą' => ['a', 'ogonek'], 'ę' => ['e', 'ogonek'], 'Ą' => ['A', 'ogonek'], 'Ę' => ['E', 'ogonek'],
        'ć' => ['c', 'kreska'], 'ń' => ['n', 'kreska'], 'ó' => ['o', 'kreska'], 'ś' => ['s', 'kreska'], 'ź' => ['z', 'kreska'],
        'ż' => ['z', 'kropka'], 'ł' => ['l', 'ukos'],
        'Ć' => ['C', 'KRESKA'], 'Ń' => ['N', 'KRESKA'], 'Ó' => ['O', 'KRESKA'], 'Ś' => ['S', 'KRESKA'], 'Ź' => ['Z', 'KRESKA'],
        'Ż' => ['Z', 'KROPKA'], 'Ł' => ['L', 'UKOS'],
        // zdarzają się w nazwach zagranicznych
        'á' => ['a', 'kreska'], 'ä' => ['a', 'kropki'], 'Č' => ['C', 'HACZYK'],
    ];

    /** Nakładki: wiersz => piksele */
    private const DODATKI = [
        'ogonek' => [8 => '...........####.'],
        'kreska' => [1 => '........###.....', 2 => '......###.......'],
        'kropka' => [1 => '......####......'],
        'ukos' => [3 => '......######....', 4 => '...######.......'],
        'KRESKA' => [0 => '.......####.....'],
        'KROPKA' => [0 => '......####......'],
        'UKOS' => [3 => '.########.......', 4 => '######..........'],
        'kropki' => [1 => '...###....###...'],
        'HACZYK' => [0 => '....###..###....'],
    ];

    /** Znaki spoza ASCII, które mają bliski odpowiednik */
    private const ZAMIENNIKI = ['”' => '"'];

    private string $ascii;

    public function __construct(string $plik)
    {
        $this->ascii = (string) file_get_contents($plik);
        if (strlen($this->ascii) !== 96 * 18) {
            throw new \RuntimeException('Uszkodzony plik czcionki');
        }
    }

    /** Kod znaku, jeśli jest w stałej części zestawu (32-126). */
    public static function kodAscii(string $znak): ?int
    {
        $znak = self::ZAMIENNIKI[$znak] ?? $znak;

        return strlen($znak) === 1 && ord($znak) >= 32 && ord($znak) < 127 ? ord($znak) : null;
    }

    public function maZnak(string $znak): bool
    {
        return self::kodAscii($znak) !== null || isset(self::POLSKIE[$znak]);
    }

    public function znak(string $znak): string
    {
        $kod = self::kodAscii($znak);
        if ($kod !== null) {
            return $this->ascii($kod);
        }
        [$baza, $dodatek] = self::POLSKIE[$znak];
        $wiersze = str_split($this->ascii(ord($baza)), 16);
        if (in_array($dodatek, ['KRESKA', 'KROPKA', 'HACZYK'], true)) {
            // Wielka litera zajmuje wiersze 1-7: skracamy ją o jeden, żeby zmieścić akcent.
            array_splice($wiersze, 3, 1);
            array_unshift($wiersze, str_repeat('0', 16));
        }
        foreach (self::DODATKI[$dodatek] as $w => $piksele) {
            $wiersze[$w] |= strtr($piksele, '.#', '01');
        }

        return implode('', $wiersze);
    }

    public static function grafika(int $i, bool $rozdzielona): string
    {
        $bity = '';
        for ($y = 0; $y < 9; $y++) {
            for ($x = 0; $x < 16; $x++) {
                $jest = $i >> (intdiv($y, 3) * 2 + intdiv($x, 8)) & 1;
                $przerwa = $rozdzielona && ($y % 3 === 2 || $x % 8 < 1 || $x % 8 > 6);
                $bity .= $jest && ! $przerwa ? '1' : '0';
            }
        }

        return $bity;
    }

    /** Nieznany wzór 12x14 przeskalowany do 16x9; cienkie linie nie znikają. */
    public static function przeskaluj(string $bity): string
    {
        $wynik = '';
        for ($y = 0; $y < 9; $y++) {
            $od = intdiv($y * 14, 9);
            $do = max($od, intdiv(($y + 1) * 14 - 1, 9));
            for ($x = 0; $x < 16; $x++) {
                $p = '0';
                for ($i = $od; $i <= $do; $i++) {
                    $p |= $bity[$i * 12 + intdiv($x * 12, 16)];
                }
                $wynik .= $p;
            }
        }

        return $wynik;
    }

    /** Rzadki znak (np. §) bez wzoru 16x9: jego kształt 12x14 z telegazety. */
    public static function wzorZrodlowy(string $znak): string
    {
        static $znaki = null;
        $znaki ??= require __DIR__ . '/../dane/znaki.php';

        return implode('', array_map(static fn ($w) => sprintf('%012b', hexdec($w)), str_split($znaki[$znak] ?? $znaki['?'], 3)));
    }

    private function ascii(int $kod): string
    {
        $bity = '';
        // W pliku oryginału zero oznacza kolor znaku, stąd odwrócenie.
        foreach (str_split(substr($this->ascii, ($kod - 32) * 18, 18)) as $bajt) {
            $bity .= sprintf('%08b', ord($bajt) ^ 0xFF);
        }

        return $bity;
    }
}
