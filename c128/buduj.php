<?php

declare(strict_types=1);

// Buduje w c128/build: telegazeta.d64 (WiC64, Ultimate II+), telegazeta-teensy.prg (TeensyROM)
// i telegazeta-wszystkie.d64 (oba programy ze wspólnym plikiem adresu)
// Użycie: php c128/buduj.php [adres konwertera]
// Narzędzia można wskazać zmiennymi środowiskowymi TASS i C1541.
if (PHP_SAPI !== 'cli') {
    exit;
}
chdir(__DIR__);
require '../src/Czcionka.php';

$adres = rtrim($argv[1] ?? 'http://10.0.1.108/telegazeta-c128', '/');
if (! preg_match('~^https?://[A-Za-z0-9./:-]+$~D', $adres) || strlen($adres) > 76) {
    exit("Nieprawidłowy adres: $adres\n");
}
$tass = getenv('TASS') ?: 'E:/laragon/www/vermeer128/tools/64tass/64tass-1.60.3243/64tass.exe';
$c1541 = getenv('C1541') ?: 'E:/laragon/www/vermeer128/GTK3VICE-3.10-win64/GTK3VICE-3.10-win64/bin/c1541.exe';

@mkdir('build');
$plik = str_pad($adres, 80, "\0");
file_put_contents('build/adres.bin', $plik);
file_put_contents('build/adres.prg', "\x00\x40" . $plik);

$czcionka = new Telegazeta\Czcionka('../dane/czcionka-ascii.bin');
$font = file_get_contents('../dane/czcionka-ascii.bin');
foreach (mb_str_split('ąćęłńóśźżĄĆĘŁŃÓŚŹŻ') as $znak) {
    foreach (str_split($czcionka->znak($znak), 8) as $bajt) {
        $font .= chr(bindec($bajt) ^ 0xFF);
    }
}
file_put_contents('build/font.bin', $font);

function uruchom(array $polecenie): void
{
    $proces = proc_open($polecenie, [0 => ['file', 'NUL', 'r'], 1 => STDOUT, 2 => STDERR], $rury);
    if ($proces === false || proc_close($proces) !== 0) {
        exit(1);
    }
}

uruchom([$tass, '-a', '-q', '-Wall', '--cbm-prg', '-l', 'build/telegazeta.lbl', '-o', 'build/telegazeta.prg', 'telegazeta.asm']);
uruchom([$tass, '-a', '-q', '-Wall', '--cbm-prg', '-D', 'TEENSY=1', '-l', 'build/telegazeta-teensy.lbl', '-o', 'build/telegazeta-teensy.prg', 'telegazeta.asm']);
uruchom([$c1541, '-format', 'telegazeta,pl', 'd64', 'build/telegazeta.d64', '-write', 'build/telegazeta.prg', 'telegazeta', '-write', 'build/adres.prg', 'adres']);
uruchom([$c1541, '-format', 'telegazeta,pl', 'd64', 'build/telegazeta-wszystkie.d64', '-write', 'build/telegazeta.prg', 'telegazeta', '-write', 'build/telegazeta-teensy.prg', 'telegazeta-tr', '-write', 'build/adres.prg', 'adres']);
echo 'Gotowe: ', realpath('build/telegazeta.d64'), ' (', filesize('build/telegazeta.prg'), " bajtów, adres $adres)\n";
echo 'Gotowe: ', realpath('build/telegazeta-teensy.prg'), ' (', filesize('build/telegazeta-teensy.prg'), " bajtów)\n";
echo 'Gotowe: ', realpath('build/telegazeta-wszystkie.d64'), " (oba programy, adres $adres)\n";
