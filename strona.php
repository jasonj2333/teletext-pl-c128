<?php

declare(strict_types=1);

// Adres dla C128: strona.php?k=1&s=100&p=01 -> zawsze 6656 bajtów i kod HTTP 200.
require __DIR__ . '/src/Telegazeta.php';

ini_set('display_errors', '0');
$pakiet = Telegazeta\Telegazeta::strona(...Telegazeta\Telegazeta::parametry($_GET))['pakiet'];

header('Content-Type: application/octet-stream');
header('Content-Length: ' . strlen($pakiet));
header('Cache-Control: no-store');
echo $pakiet;
