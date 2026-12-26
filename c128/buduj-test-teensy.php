<?php

declare(strict_types=1);

// Buduje w c128/build sprawdzenie sieci TeensyROM:
//   test-teensy.prg    program trybu 128 (firmware od 0.9.1 uruchamia go z menu karty), także na test-teensy.d64
//   test-teensy-09.prg to samo dla starszego firmware, które zna tylko tryb 64: rusza w trybie 64,
//                      a po naciśnięciu RESET zostaje w pamięci i w trybie 128 startuje przez SYS 7181
// Użycie: php c128/buduj-test-teensy.php [adres konwertera]
if (PHP_SAPI !== 'cli') {
    exit;
}
chdir(__DIR__);

$adres = rtrim($argv[1] ?? 'http://10.0.1.108/telegazeta-c128', '/');
if (! preg_match('~^http://[a-z0-9./:-]+$~D', $adres) || strlen($adres) > 76) {
    exit("Nieprawidłowy adres: $adres\n");
}
$tass = getenv('TASS') ?: 'E:/laragon/www/vermeer128/tools/64tass/64tass-1.60.3243/64tass.exe';
$c1541 = getenv('C1541') ?: 'E:/laragon/www/vermeer128/GTK3VICE-3.10-win64/GTK3VICE-3.10-win64/bin/c1541.exe';

@mkdir('build');
file_put_contents('build/adres.bin', str_pad($adres, 80, "\0"));

function uruchom(array $polecenie): void
{
    $proces = proc_open($polecenie, [0 => ['file', 'NUL', 'r'], 1 => STDOUT, 2 => STDERR], $rury);
    if ($proces === false || proc_close($proces) !== 0) {
        exit(1);
    }
}

uruchom([$tass, '-a', '-q', '-Wall', '--cbm-prg', '-l', 'build/test-teensy.lbl', '-o', 'build/test-teensy.prg', 'test-teensy.asm']);
// linia 10 SYS 2061 od $0801, pod $080d skok do programu, potem dopełnienie do $1c01
$prg = file_get_contents('build/test-teensy.prg');
$start = 0x1C01 + 12;
$wstep = "\x0b\x08\x0a\x00\x9e2061\x00\x00\x00" . pack('Cv', 0x4C, $start);
file_put_contents('build/test-teensy-09.prg', "\x01\x08" . str_pad($wstep, 0x1C01 - 0x0801, "\0") . substr($prg, 2));

uruchom([$c1541, '-format', 'test teensy,tt', 'd64', 'build/test-teensy.d64', '-write', 'build/test-teensy.prg', 'test']);
echo 'Gotowe: ', realpath('build/test-teensy.d64'), ' (', filesize('build/test-teensy.prg'), " bajtów, adres $adres)\n";
