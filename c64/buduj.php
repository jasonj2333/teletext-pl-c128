<?php

declare(strict_types=1);

// Buduje c64/build/telegazeta-c64.d64: przeglądarkę własnych stron na C64 z Ultimate
// Użycie: php c64/buduj.php [adres konwertera]
// Narzędzia można wskazać zmiennymi środowiskowymi TASS i C1541.
if (PHP_SAPI !== 'cli') {
    exit;
}
chdir(__DIR__);
require '../src/Czcionka.php';
require '../src/Czcionka64.php';

use Telegazeta\Czcionka64;

$adres = rtrim($argv[1] ?? 'http://10.0.1.108/telegazeta-c128', '/');
if (! preg_match('~^http://[A-Za-z0-9./:-]+$~D', $adres) || strlen($adres) > 75) {
    exit("Nieprawidłowy adres: $adres\n");
}
$tass = getenv('TASS') ?: 'E:/laragon/www/vermeer128/tools/64tass/64tass-1.60.3243/64tass.exe';
$c1541 = getenv('C1541') ?: 'E:/laragon/www/vermeer128/GTK3VICE-3.10-win64/GTK3VICE-3.10-win64/bin/c1541.exe';

@mkdir('build');
$plik = str_pad($adres, 80, "\0");
file_put_contents('build/adres.bin', $plik);
file_put_contents('build/adres.prg', "\x00\x40" . $plik);

$font = '';
for ($kod = 32; $kod < 127; $kod++) {
    $font .= Czcionka64::bajty(Czcionka64::znak(chr($kod)));
}
$font .= str_repeat("\0", 8);
foreach (mb_str_split(Czcionka64::POLSKIE) as $znak) {
    $font .= Czcionka64::bajty(Czcionka64::znak($znak));
}
file_put_contents('build/font8.bin', $font);

foreach ([
    [$tass, '-a', '-q', '-Wall', '--cbm-prg', '-l', 'build/telegazeta64.lbl', '-o', 'build/telegazeta64.prg', 'telegazeta64.asm'],
    [$c1541, '-format', 'moja tg,64', 'd64', 'build/telegazeta-c64.d64', '-write', 'build/telegazeta64.prg', 'telegazeta64', '-write', 'build/adres.prg', 'adres'],
] as $polecenie) {
    $proces = proc_open($polecenie, [0 => ['file', 'NUL', 'r'], 1 => STDOUT, 2 => STDERR], $rury);
    if ($proces === false || proc_close($proces) !== 0) {
        exit(1);
    }
}
echo 'Gotowe: ', realpath('build/telegazeta-c64.d64'), ' (', filesize('build/telegazeta64.prg'), " bajtów, adres $adres)\n";
