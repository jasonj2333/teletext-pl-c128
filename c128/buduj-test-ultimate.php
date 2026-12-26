<?php

declare(strict_types=1);

// Buduje c128/build/test-ultimate.d64: sprawdzenie sieci Ultimate II+ w trybie 128.
// Użycie: php c128/buduj-test-ultimate.php [adres konwertera]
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

uruchom([$tass, '-a', '-q', '-Wall', '--cbm-prg', '-l', 'build/test-ultimate.lbl', '-o', 'build/test-ultimate.prg', 'test-ultimate.asm']);
uruchom([$c1541, '-format', 'test ultimate,ut', 'd64', 'build/test-ultimate.d64', '-write', 'build/test-ultimate.prg', 'test']);
echo 'Gotowe: ', realpath('build/test-ultimate.d64'), ' (', filesize('build/test-ultimate.prg'), " bajtów, adres $adres)\n";
