<?php

declare(strict_types=1);

namespace Telegazeta;

/** Wzory 8x8 pikseli dla C64 (1 = kolor znaku). Kształty ASCII według font8x8 (Daniel Hepper, domena publiczna). */
final class Czcionka64
{
    /** Kolejność polskich liter w zestawie programu: kody 128-145 */
    public const POLSKIE = 'ąćęłńóśźżĄĆĘŁŃÓŚŹŻ';

    /** Znaki 32-126 po 8 bajtów; najmłodszy bit to lewy piksel */
    private const ASCII = '0000000000000000183C3C1818001800363600000000000036367F367F3636000C3E031E301F0C00006333180C6663001C361C6E3B336E000606030000000000'
        . '180C0606060C1800060C1818180C060000663CFF3C660000000C0C3F0C0C000000000000000C0C060000003F0000000000000000000C0C006030180C06030100'
        . '3E63737B6F673E000C0E0C0C0C0C3F001E33301C06333F001E33301C30331E00383C36337F3078003F031F3030331E001C06031F33331E003F3330180C0C0C00'
        . '1E33331E33331E001E33333E30180E00000C0C00000C0C00000C0C00000C0C06180C0603060C180000003F00003F0000060C1830180C06001E3330180C000C00'
        . '3E637B7B7B031E000C1E33333F3333003F66663E66663F003C66030303663C001F36666666361F007F46161E16467F007F46161E16060F003C66030373667C00'
        . '3333333F333333001E0C0C0C0C0C1E007830303033331E006766361E366667000F06060646667F0063777F7F6B63630063676F7B736363001C36636363361C00'
        . '3F66663E06060F001E3333333B1E38003F66663E366667001E33070E38331E003F2D0C0C0C0C1E003333333333333F0033333333331E0C006363636B7F776300'
        . '6363361C1C3663003333331E0C0C1E007F6331184C667F001E06060606061E0003060C18306040001E18181818181E00081C36630000000000000000000000FF'
        . '0C0C18000000000000001E303E336E000706063E66663B0000001E3303331E003830303E33336E0000001E333F031E001C36060F06060F0000006E33333E301F'
        . '0706366E666667000C000E0C0C0C1E00300030303033331E070666361E3667000E0C0C0C0C0C1E000000337F7F6B630000001F333333330000001E3333331E00'
        . '00003B66663E060F00006E33333E307800003B6E66060F0000003E031E301F00080C3E0C0C2C18000000333333336E0000003333331E0C000000636B7F7F3600'
        . '000063361C36630000003333333E301F00003F190C263F00380C0C070C0C38001818180018181800070C0C380C0C07006E3B000000000000';

    /** Polska litera => [litera bazowa, wiersz => piksele dodatku] */
    private const DODATKI = [
        'ą' => ['a', [7 => '...##...']], 'ę' => ['e', [7 => '...##...']], 'Ą' => ['A', [7 => '....##..']], 'Ę' => ['E', [7 => '....##..']],
        'ć' => ['c', [0 => '...##...', 1 => '..##....']], 'ń' => ['n', [0 => '...##...', 1 => '..##....']],
        'ó' => ['o', [0 => '...##...', 1 => '..##....']], 'ś' => ['s', [0 => '...##...', 1 => '..##....']],
        'ź' => ['z', [0 => '...##...', 1 => '..##....']], 'ż' => ['z', [0 => '..##....']], 'ł' => ['l', [2 => '...###..', 3 => '.####...']],
        'á' => ['a', [0 => '...##...', 1 => '..##....']], 'ä' => ['a', [0 => '.##.##..']],
        'Ł' => ['L', [2 => '.####...', 3 => '###.....']],
    ];

    /** Wielkie litery z akcentem u góry: niższe o dwa wiersze */
    private const WIELKIE = [
        'Ć' => '30003C6603663C00', 'Ń' => '3000676F7B736300', 'Ó' => '30003E6363633E00',
        'Ś' => '18003E031E301F00', 'Ź' => '30007F3018067F00', 'Ż' => '1C007F3018067F00',
    ];

    /** Wzór znaku: 64 cyfry 0/1 */
    public static function znak(string $znak): string
    {
        $kod = Czcionka::kodAscii($znak);
        $hex = self::WIELKIE[$znak] ?? ($kod === null ? null : substr(self::ASCII, ($kod - 32) * 16, 16));
        if ($hex !== null) {
            return implode('', array_map(static fn ($b) => strrev(sprintf('%08b', hexdec($b))), str_split($hex, 2)));
        }
        if (! isset(self::DODATKI[$znak])) {
            return self::przeskaluj(Czcionka::wzorZrodlowy($znak), 12, 14);
        }
        [$baza, $dodatki] = self::DODATKI[$znak];
        $wiersze = str_split(self::znak($baza), 8);
        foreach ($dodatki as $w => $piksele) {
            $wiersze[$w] |= strtr($piksele, '.#', '01');
        }

        return implode('', $wiersze);
    }

    /** Pole grafiki 2x3 */
    public static function grafika(int $i, bool $rozdzielona): string
    {
        $bity = '';
        for ($y = 0; $y < 8; $y++) {
            $rzad = [0, 0, 0, 1, 1, 2, 2, 2][$y];
            for ($x = 0; $x < 8; $x++) {
                $jest = $i >> ($rzad * 2 + intdiv($x, 4)) & 1;
                $przerwa = $rozdzielona && ($x % 4 === 3 || in_array($y, [2, 4, 7], true));
                $bity .= $jest && ! $przerwa ? '1' : '0';
            }
        }

        return $bity;
    }

    /** Zmniejsza wzór do 8x8; piksel zostaje, gdy wypada na nim choć jeden zapalony. */
    public static function przeskaluj(string $bity, int $szer, int $wys): string
    {
        $wynik = str_repeat('0', 64);
        for ($i = 0; $i < $szer * $wys; $i++) {
            if ($bity[$i] === '1') {
                $wynik[intdiv(intdiv($i, $szer) * 8, $wys) * 8 + intdiv($i % $szer * 8, $szer)] = '1';
            }
        }

        return $wynik;
    }

    public static function bajty(string $bity): string
    {
        return implode('', array_map(static fn ($b) => chr(bindec($b)), str_split($bity, 8)));
    }
}
