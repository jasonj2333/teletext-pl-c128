<?php

declare(strict_types=1);

namespace Telegazeta;

/**
 * Zamienia obrazek strony (480x336) na siatkę 40x24 pól.
 * Pole: ['typ', 'wartosc', 'czesc', 'znak' => kolor RGB, 'tlo' => kolor RGB]
 *   typ:   Z = znak, M = grafika, S = grafika rozdzielona, X = nieznany wzór (wartosc = surowe piksele)
 *   czesc: N = normalny, H* = podwójna wysokość, W* = podwójna szerokość, D* = oba naraz
 */
final class Rozpoznawanie
{
    public const KOLUMNY = 40;
    public const WIERSZE = 24;

    /** Część znaku => [mnożnik x, mnożnik y, połówka x, połówka y] */
    public const CZESCI = [
        'N' => [1, 1, 0, 0],
        'Hg' => [1, 2, 0, 0], 'Hd' => [1, 2, 0, 1],
        'Wl' => [2, 1, 0, 0], 'Wp' => [2, 1, 1, 0],
        'Dgl' => [2, 2, 0, 0], 'Dgp' => [2, 2, 1, 0], 'Ddl' => [2, 2, 0, 1], 'Ddp' => [2, 2, 1, 1],
    ];

    /** @var array<string, list<array{0:string,1:string|int,2:string,3:int}>> wzór => możliwe [typ, wartość, część, ważność] */
    private array $wzory = [];

    public function __construct(string $plikZnakow)
    {
        $znaki = [];
        foreach (require $plikZnakow as $znak => $hex) {
            $znaki[] = ['Z', (string) $znak, implode('', array_map(
                static fn ($w) => sprintf('%012b', hexdec($w)), str_split($hex, 3)
            ))];
        }
        $grafika = [];
        for ($i = 1; $i < 64; $i++) {
            $grafika[] = ['M', $i, self::mozaika($i, false)];
            $grafika[] = ['S', $i, self::mozaika($i, true)];
        }

        $waga = 0;
        foreach (array_keys(self::CZESCI) as $czesc) {
            // Najpierw znaki, potem grafika; normalny rozmiar przed powiększonym.
            foreach ([$znaki, $czesc === 'N' || $czesc[0] === 'H' ? $grafika : []] as $grupa) {
                $waga++;
                foreach ($grupa as [$typ, $wartosc, $bity]) {
                    $this->wzory[self::powieksz($bity, 12, 14, $czesc)][] = [$typ, $wartosc, $czesc, $waga];
                }
            }
        }
    }

    /** @return list<list<array>> */
    public function siatka(string $png): array
    {
        $obraz = @imagecreatefromstring($png);
        if ($obraz === false || imagesx($obraz) !== 480 || imagesy($obraz) !== 336) {
            throw new \RuntimeException('Nieoczekiwany format obrazka telegazety');
        }
        imagepalettetotruecolor($obraz);

        $siatka = [];
        for ($w = 0; $w < self::WIERSZE; $w++) {
            for ($k = 0; $k < self::KOLUMNY; $k++) {
                $siatka[$w][$k] = $this->pole($obraz, $k * 12, $w * 14);
            }
        }

        return self::rozstrzygnij($siatka);
    }

    private function pole(\GdImage $obraz, int $x0, int $y0): array
    {
        $a = imagecolorat($obraz, $x0, $y0) & 0xFFFFFF;
        $b = null;
        $bity = '';
        for ($y = 0; $y < 14; $y++) {
            for ($x = 0; $x < 12; $x++) {
                $kolor = imagecolorat($obraz, $x0 + $x, $y0 + $y) & 0xFFFFFF;
                if ($kolor === $a) {
                    $bity .= '0';
                } else {
                    $b ??= $kolor;
                    $bity .= '1';
                }
            }
        }
        if ($b === null) {
            return ['typ' => 'Z', 'wartosc' => ' ', 'czesc' => 'N', 'znak' => $a, 'tlo' => $a];
        }

        // Nie wiemy, który z dwóch kolorów jest tłem, więc zbieramy obie możliwości.
        $odwrotne = strtr($bity, '01', '10');
        $odwrocony = substr_count($bity, '1') > 84;
        $mozliwe = [];
        foreach ([[$bity, $b, $a, $odwrocony], [$odwrotne, $a, $b, ! $odwrocony]] as [$wzor, $znak, $tlo, $gorszy]) {
            foreach ($this->wzory[$wzor] ?? [] as [$typ, $wartosc, $czesc, $waga]) {
                $mozliwe[] = ['typ' => $typ, 'wartosc' => $wartosc, 'czesc' => $czesc, 'znak' => $znak, 'tlo' => $tlo, 'waga' => $waga * 2 + (int) $gorszy];
            }
        }
        if (! $mozliwe) {
            return ['typ' => 'X', 'wartosc' => $odwrocony ? $odwrotne : $bity, 'czesc' => 'N', 'znak' => $odwrocony ? $a : $b, 'tlo' => $odwrocony ? $b : $a];
        }
        usort($mozliwe, static fn ($x, $y) => $x['waga'] <=> $y['waga']);

        return $mozliwe[0] + ['mozliwe' => $mozliwe];
    }

    /**
     * Połówki różnych znaków bywają identyczne (góra P i R). Wybieramy ten znak,
     * którego pozostałe części leżą w sąsiednich polach.
     */
    private static function rozstrzygnij(array $siatka): array
    {
        $wynik = $siatka;
        foreach ($siatka as $w => $wiersz) {
            foreach ($wiersz as $k => $pole) {
                $rekord = -1.0;
                foreach (isset($pole['mozliwe'][1]) && $pole['czesc'] !== 'N' ? $pole['mozliwe'] : [] as $m) {
                    $zgodne = 0;
                    $wszystkie = 0;
                    [$mx, $my, $px, $py] = self::CZESCI[$m['czesc']];
                    foreach (self::CZESCI as $czesc => [$sx, $sy, $qx, $qy]) {
                        if ([$sx, $sy] !== [$mx, $my] || $czesc === $m['czesc']) {
                            continue;
                        }
                        $wszystkie++;
                        foreach ($siatka[$w + $qy - $py][$k + $qx - $px]['mozliwe'] ?? [] as $s) {
                            if ($s['typ'] === $m['typ'] && $s['wartosc'] === $m['wartosc'] && $s['czesc'] === $czesc) {
                                $zgodne++;
                                break;
                            }
                        }
                    }
                    $ocena = $wszystkie ? $zgodne / $wszystkie : 0.0;
                    if ($ocena > $rekord) {
                        $rekord = $ocena;
                        $wynik[$w][$k] = $m;
                    }
                }
                unset($wynik[$w][$k]['mozliwe'], $wynik[$w][$k]['waga']);
            }
        }

        return $wynik;
    }

    /** Tekst strony; znaki powiększone liczone są raz. @return list<string> */
    public static function tekst(array $siatka): array
    {
        $wiersze = [];
        foreach ($siatka as $wiersz) {
            $t = '';
            foreach ($wiersz as $p) {
                $t .= $p['typ'] === 'Z' && in_array($p['czesc'], ['N', 'Hg', 'Wl', 'Dgl'], true)
                    ? $p['wartosc']
                    : (in_array($p['czesc'], ['Wp', 'Dgp'], true) ? '' : ' ');
            }
            $wiersze[] = rtrim($t);
        }

        return $wiersze;
    }

    /** Powiększa wzór i wycina z niego jedną część o pierwotnym rozmiarze. */
    public static function powieksz(string $bity, int $szer, int $wys, string $czesc): string
    {
        [$mx, $my, $px, $py] = self::CZESCI[$czesc];
        $wynik = '';
        for ($y = 0; $y < $wys; $y++) {
            for ($x = 0; $x < $szer; $x++) {
                $wynik .= $bity[intdiv($y + $py * $wys, $my) * $szer + intdiv($x + $px * $szer, $mx)];
            }
        }

        return $wynik;
    }

    /** Blok grafiki 2x3; bity 0-5: lewy górny, prawy górny, lewy środkowy... */
    private static function mozaika(int $i, bool $rozdzielona): string
    {
        $bity = '';
        for ($y = 0; $y < 14; $y++) {
            $rzad = $y < 4 ? 0 : ($y < 10 ? 1 : 2);
            for ($x = 0; $x < 12; $x++) {
                $jest = $i >> ($rzad * 2 + intdiv($x, 6)) & 1;
                $przerwa = $rozdzielona && (in_array($x % 6, [0, 5], true) || in_array($y, [0, 4, 9, 13], true));
                $bity .= $jest && ! $przerwa ? '1' : '0';
            }
        }

        return $bity;
    }
}
