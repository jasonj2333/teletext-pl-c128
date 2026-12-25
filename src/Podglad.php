<?php

declare(strict_types=1);

namespace Telegazeta;

/** Rysuje pakiet tak, jak zrobi to C128: tylko z bajtów, które do niego trafią. */
final class Podglad
{
    public static function obraz(string $pakiet): \GdImage
    {
        $rgb = array_flip(Pakiet::KOLORY);
        $obraz = imagecreatetruecolor(640, 216);
        for ($i = 0; $i < 960; $i++) {
            $atrybut = ord($pakiet[Pakiet::ATRYBUTY + $i]);
            $znak = $rgb[$atrybut >> 4];
            $tlo = $rgb[$atrybut & 15];
            $adres = Pakiet::ZESTAW + ((ord($pakiet[$i]) - 32) & 255) * 18;
            for ($y = 0; $y < 9; $y++) {
                $linia = ord($pakiet[$adres + $y * 2]) << 8 | ord($pakiet[$adres + $y * 2 + 1]);
                for ($x = 0; $x < 16; $x++) {
                    imagesetpixel($obraz, ($i % 40) * 16 + $x, intdiv($i, 40) * 9 + $y, $linia >> (15 - $x) & 1 ? $tlo : $znak);
                }
            }
        }

        return $obraz;
    }
}
