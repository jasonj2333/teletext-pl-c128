<?php

declare(strict_types=1);

namespace Telegazeta;

/** Składa pakiet 9280 bajtów dla C64: nagłówek, obraz hires i kolory pól. Układ opisany jest w README.md. */
final class Pakiet64
{
    public const ROZMIAR = 9280;
    public const WERSJA = 2;
    public const KOLORY = 8256;
    public const OBRAZ = 64;

    /** Kolor RGB => kolor C64 */
    private const VIC = [
        0x000000 => 0, 0xFFFFFF => 1, 0xFF0000 => 2, 0x00FFFF => 3, 0xFF00FF => 4, 0x00FF00 => 5, 0x0000FF => 6, 0xFFFF00 => 7,
    ];

    public static function zbuduj(array $siatka, array $info): string
    {
        $kolory = '';
        $obraz = '';
        foreach ($siatka as $wiersz) {
            foreach ($wiersz as $p) {
                $znak = self::kolor($p['znak']);
                $tlo = self::kolor($p['tlo']);
                if ($p['typ'] === 'Z' && $tlo === 0) {
                    $znak = [2 => 10, 6 => 14][$znak] ?? $znak; // cienkie litery: jaśniejszy czerwony i niebieski
                }
                $kolory .= chr($znak << 4 | $tlo);
                $obraz .= Czcionka64::bajty(self::wzor($p));
            }
        }

        return Pakiet::naglowek($info, self::WERSJA) . str_pad($obraz, 8192, "\0") . str_pad($kolory, 1024, "\0");
    }

    private static function wzor(array $p): string
    {
        $bity = match ($p['typ']) {
            'X' => Czcionka64::przeskaluj($p['wartosc'], 12, 14),
            'M', 'S' => Czcionka64::grafika($p['wartosc'], $p['typ'] === 'S'),
            default => Czcionka64::znak($p['wartosc']),
        };

        return Rozpoznawanie::powieksz($bity, 8, 8, $p['czesc']);
    }

    private static function kolor(int $rgb): int
    {
        return self::VIC[$rgb] ?? self::VIC[($rgb & 0x800000 ? 0xFF0000 : 0) | ($rgb & 0x8000 ? 0xFF00 : 0) | ($rgb & 0x80 ? 0xFF : 0)];
    }

    /** Rysuje pakiet tak, jak zrobi to C64. */
    public static function podglad(string $pakiet): \GdImage
    {
        $rgb = [0x000000, 0xFFFFFF, 0x9F4E44, 0x6ABFC6, 0xA057A3, 0x5CAB5E, 0x50459B, 0xC9D487, 0xA1683C, 0x6D5412, 0xCB7E75, 0x626262, 0x898989, 0x9AE29B, 0x887ECB, 0xADADAD];
        $im = imagecreatetruecolor(320, 192);
        for ($i = 0; $i < 7680; $i++) {
            $pole = intdiv($i, 8);
            $kolor = ord($pakiet[self::KOLORY + $pole]);
            for ($x = 0; $x < 8; $x++) {
                $jest = ord($pakiet[self::OBRAZ + $i]) >> (7 - $x) & 1;
                imagesetpixel($im, $pole % 40 * 8 + $x, intdiv($pole, 40) * 8 + $i % 8, $rgb[$jest ? $kolor >> 4 : $kolor & 15]);
            }
        }

        return $im;
    }
}
