<?php

declare(strict_types=1);

namespace Telegazeta;

require_once __DIR__ . '/Zrodlo.php';
require_once __DIR__ . '/Rozpoznawanie.php';
require_once __DIR__ . '/Czcionka.php';
require_once __DIR__ . '/Pakiet.php';
require_once __DIR__ . '/Czcionka64.php';
require_once __DIR__ . '/Pakiet64.php';
require_once __DIR__ . '/Wlasna.php';

/** Łączy pobieranie, rozpoznawanie i pakowanie strony. */
final class Telegazeta
{
    private const KATALOG = __DIR__ . '/..';

    private const KANAL_WLASNY = '9';

    /** @return array{pakiet:string, siatka:array, info:array, tekst:list<string>, png:string, uproszczone:int, uwagi?:list<string>} */
    public static function strona(string $kanal, int $strona, int $podstrona): array
    {
        if ($kanal === self::KANAL_WLASNY) {
            return self::wlasna(self::KATALOG . '/strony', $strona, $podstrona);
        }
        $dane = (new Zrodlo(self::KATALOG . '/cache'))->pobierz($kanal, $strona, $podstrona);

        return self::przetworz($dane, $kanal, $strona, $podstrona);
    }

    public static function wlasna(string $katalog, int $strona, int $podstrona): array
    {
        $w = (new Wlasna($katalog))->strona($strona, $podstrona);
        if ($w === null) {
            return self::przetworz(['status' => 1, 'png' => '', 'htm' => ''], self::KANAL_WLASNY, $strona, $podstrona);
        }
        $pakiet = new Pakiet(new Czcionka(self::KATALOG . '/dane/czcionka-ascii.bin'));
        $info = ['kanal' => self::KANAL_WLASNY, 'strona' => $strona, 'podstrona' => $podstrona, 'status' => 0] + $w;
        $bajty = $pakiet->zbuduj($w['siatka'], $info);

        return ['pakiet' => $bajty, 'siatka' => $w['siatka'], 'info' => $info, 'tekst' => Rozpoznawanie::tekst($w['siatka']), 'png' => '', 'uproszczone' => $pakiet->uproszczone, 'uwagi' => $w['uwagi']];
    }

    public static function przetworz(array $dane, string $kanal, int $strona, int $podstrona): array
    {
        $info = ['kanal' => $kanal, 'strona' => $strona, 'podstrona' => $podstrona, 'status' => $dane['status']];
        $pakiet = new Pakiet(new Czcionka(self::KATALOG . '/dane/czcionka-ascii.bin'));

        if ($dane['status'] === 0) {
            try {
                $siatka = (new Rozpoznawanie(self::KATALOG . '/dane/znaki.php'))->siatka($dane['png']);
                $pelne = $info + Zrodlo::nawigacja($dane['htm'], $strona, $podstrona);
                $bajty = $pakiet->zbuduj($siatka, $pelne);

                return ['pakiet' => $bajty, 'siatka' => $siatka, 'info' => $pelne, 'tekst' => Rozpoznawanie::tekst($siatka), 'png' => $dane['png'], 'uproszczone' => $pakiet->uproszczone];
            } catch (\RuntimeException) {
                $info['status'] = 2;
            }
        }

        $linie = $info['status'] === 1
            ? ["Nie ma strony $strona/$podstrona", 'Wpisz inny numer strony']
            : ['Nie udało się pobrać strony', 'Spróbuj ponownie za chwilę'];
        $siatka = Pakiet::siatkaKomunikatu($linie);

        return ['pakiet' => $pakiet->zbuduj($siatka, $info), 'siatka' => $siatka, 'info' => $info, 'tekst' => $linie, 'png' => '', 'uproszczone' => 0];
    }

    /** Odczytuje k, s, p z adresu; błędne wartości zastępuje domyślnymi. @return array{0:string,1:int,2:int} */
    public static function parametry(array $get): array
    {
        $tekst = static fn (string $k): string => is_string($get[$k] ?? null) ? $get[$k] : '';
        $kanal = isset(Zrodlo::KANALY[$tekst('k')]) ? $tekst('k') : '1';
        $strona = preg_match('/^[1-8]\d\d$/D', $tekst('s')) ? (int) $tekst('s') : 100;
        $podstrona = preg_match('/^\d{1,2}$/D', $tekst('p')) ? max(1, (int) $tekst('p')) : 1;

        return [$kanal, $strona, $podstrona];
    }
}
