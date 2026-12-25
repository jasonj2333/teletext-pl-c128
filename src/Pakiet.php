<?php

declare(strict_types=1);

namespace Telegazeta;

/** Składa pakiet 6656 bajtów dla C128. Układ opisany jest w README.md. */
final class Pakiet
{
    public const ROZMIAR = 6656;
    public const ZNAKI = 0;
    public const NAGLOWEK = 960;
    public const ATRYBUTY = 1024;
    public const ZESTAW = 2048;

    /** Kolor RGB => kolor VDC (RGBI), jak w oryginalnym programie */
    public const KOLORY = [
        0x000000 => 0x0, 0x0000FF => 0x2, 0x00FF00 => 0x4, 0x00FFFF => 0x7,
        0xFF0000 => 0x8, 0xFF00FF => 0xB, 0xFFFF00 => 0xD, 0xFFFFFF => 0xF,
    ];

    /** Ile pól trzeba było uprościć z braku miejsca w zestawie znaków */
    public int $uproszczone = 0;

    public function __construct(private Czcionka $czcionka)
    {
    }

    /** @param array $info kanal, strona, podstrona, status oraz wynik Zrodlo::nawigacja() */
    public function zbuduj(array $siatka, array $info): string
    {
        $kody = '';
        $atrybuty = '';
        $wzory = [];
        $licznik = [];
        $zajete = [];
        foreach ($siatka as $w => $wiersz) {
            foreach ($wiersz as $k => $p) {
                $ascii = $p['typ'] === 'Z' && $p['czesc'] === 'N' ? Czcionka::kodAscii($p['wartosc']) : null;
                if ($ascii !== null) {
                    $zajete[$ascii] = true;
                    $pola[$w][$k] = $ascii;
                } else {
                    $wzor = $this->wzor($p);
                    $pola[$w][$k] = "w$wzor";
                    $licznik["w$wzor"] = ($licznik["w$wzor"] ?? 0) + 1;
                }
                $atrybuty .= chr(self::kolor($p['znak']) << 4 | self::kolor($p['tlo']));
            }
        }

        // Wolne kody: 128-255, potem 0-31, a na końcu nieużyte na tej stronie
        // małe litery i interpunkcja. Cyfry, wielkie litery i ./:+- zostają dla paska stanu na C128.
        $wolne = array_merge(range(128, 255), range(0, 31));
        foreach ([...range(122, 97), ...range(126, 123), ...range(96, 91), 64, ...range(63, 59), ...range(44, 33)] as $kod) {
            if (! isset($zajete[$kod]) && $kod !== 43) {
                $wolne[] = $kod;
            }
        }

        $zestaw = array_fill(0, 256, str_repeat('0', 144));
        for ($kod = 32; $kod < 127; $kod++) {
            $zestaw[$kod] = $this->czcionka->znak(chr($kod));
        }
        arsort($licznik);
        $przydzial = [];
        foreach (array_keys($licznik) as $klucz) {
            $wzor = substr($klucz, 1);
            if ($wolne) {
                $kod = array_shift($wolne);
                $zestaw[$kod] = $wzor;
            } else {
                $kod = $this->najblizszy($wzor, $zestaw);
                $this->uproszczone += $licznik[$klucz];
            }
            $przydzial[$klucz] = $kod;
        }
        foreach ($pola as $wiersz) {
            foreach ($wiersz as $p) {
                $kody .= chr(is_int($p) ? $p : $przydzial[$p]);
            }
        }

        return $kody . $this->naglowek($info) . str_pad($atrybuty, 1024, "\0") . self::zapiszZestaw($zestaw);
    }

    /** Strona z komunikatem, w tym samym formacie co zwykła. */
    public function komunikat(array $linie, array $info): string
    {
        $puste = ['typ' => 'Z', 'wartosc' => ' ', 'czesc' => 'N', 'znak' => 0xFFFFFF, 'tlo' => 0x000000];
        $siatka = array_fill(0, 24, array_fill(0, 40, $puste));
        foreach ($linie as $n => $linia) {
            foreach (mb_str_split(mb_substr($linia, 0, 38)) as $k => $znak) {
                $siatka[9 + $n * 2][$k + 1] = ['wartosc' => $znak, 'znak' => $n ? 0xFFFFFF : 0xFFFF00] + $puste;
            }
        }

        return $this->zbuduj($siatka, $info);
    }

    private function wzor(array $p): string
    {
        $bity = match (true) {
            $p['typ'] === 'X' => Czcionka::przeskaluj($p['wartosc']),
            $p['typ'] === 'M', $p['typ'] === 'S' => Czcionka::grafika($p['wartosc'], $p['typ'] === 'S'),
            $this->czcionka->maZnak($p['wartosc']) => $this->czcionka->znak($p['wartosc']),
            default => Czcionka::przeskaluj(self::wzorZrodlowy($p['wartosc'])),
        };

        return Rozpoznawanie::powieksz($bity, 16, 9, $p['czesc']);
    }

    /** Rzadki znak (np. §) bez wzoru 16x9: bierzemy jego kształt z telegazety. */
    private static function wzorZrodlowy(string $znak): string
    {
        static $znaki = null;
        $znaki ??= require __DIR__ . '/../dane/znaki.php';

        return implode('', array_map(static fn ($w) => sprintf('%012b', hexdec($w)), str_split($znaki[$znak] ?? $znaki['?'], 3)));
    }

    private function najblizszy(string $wzor, array $zestaw): int
    {
        $najlepszy = 32;
        $roznica = PHP_INT_MAX;
        foreach ($zestaw as $kod => $z) {
            $r = substr_count($wzor ^ $z, "\1");
            if ($r < $roznica) {
                [$najlepszy, $roznica] = [$kod, $r];
            }
        }

        return $najlepszy;
    }

    private static function kolor(int $rgb): int
    {
        return self::KOLORY[$rgb] ?? (($rgb >> 16 & 0x80) >> 4 | ($rgb >> 8 & 0x80) >> 5 | ($rgb & 0x80) >> 6);
    }

    private function naglowek(array $i): string
    {
        $nr = static fn (int $s): string => $s ? sprintf('%03d', $s) : '   ';
        $h = "TG\x01" . chr($i['status']) . $i['kanal'] . $nr($i['strona']) . $nr($i['poprzednia'] ?? 0) . $nr($i['nastepna'] ?? 0);
        for ($n = 0; $n < 4; $n++) {
            $h .= $nr($i['przyciski'][$n] ?? 0);
        }
        // Bajty 1000 i 1001: podstrona i ich liczba, tak samo jak w plikach VTX oryginału.
        $h = str_pad($h, 40, "\0") . chr($i['podstrona']) . chr($i['podstron'] ?? 1)
            . (new \DateTimeImmutable('now', new \DateTimeZone('Europe/Warsaw')))->format('H:i');

        return str_pad($h, 64, "\0");
    }

    /** Zestaw w kolejności VDC-BASIC: pierwszy wzór to kod 32, ostatni to kod 31. */
    private static function zapiszZestaw(array $zestaw): string
    {
        $dane = '';
        for ($i = 0; $i < 256; $i++) {
            foreach (str_split($zestaw[($i + 32) & 255], 8) as $bajt) {
                $dane .= chr(bindec($bajt) ^ 0xFF);
            }
        }

        return $dane;
    }
}
