<?php

declare(strict_types=1);

// Podgląd w przeglądarce: po lewej obraz złożony z pakietu dla C128, po prawej oryginał.
require __DIR__ . '/src/Telegazeta.php';
require __DIR__ . '/src/Podglad.php';

use Telegazeta\{Pakiet, Podglad, Telegazeta, Zrodlo};

[$k, $s, $p] = Telegazeta::parametry($_GET);
$w = Telegazeta::strona($k, $s, $p);
ob_start();
imagepng(Podglad::obraz($w['pakiet']));
$obraz = base64_encode((string) ob_get_clean());

$h = substr($w['pakiet'], Pakiet::NAGLOWEK, 64);
$podstron = max(1, ord($h[41]));
$adres = static fn (int|string $s, int $p = 1, ?string $kanal = null): string => '?' . http_build_query(['k' => $kanal ?? $k, 's' => $s, 'p' => $p]);
$poprzednia = (int) substr($h, 8, 3) ?: max(100, $s - 1);
$nastepna = (int) substr($h, 11, 3) ?: min(899, $s + 1);
?>
<!doctype html>
<html lang="pl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?= Zrodlo::KANALY[$k]['nazwa'] ?> <?= $s ?>/<?= $p ?> – Telegazeta C128</title>
<style>
body{background:#16181d;color:#e6e6e6;font:16px/1.5 system-ui,sans-serif;margin:0;padding:20px}
a{color:#8ecbff;margin-right:12px}a.tu{color:#fff;font-weight:700;text-decoration:none}
form,nav{margin:0 0 14px}input,button{font:inherit;padding:4px 8px}input{width:5em}
.obrazy{display:flex;flex-wrap:wrap;gap:20px}figure{margin:0;flex:1 1 420px;max-width:640px}
img{width:100%;aspect-ratio:4/3;image-rendering:pixelated;display:block}figcaption{color:#aaa;margin-bottom:6px}
pre{background:#0b0c0f;padding:12px;overflow:auto;max-width:640px}
</style>
</head>
<body>
<nav><?php foreach (Zrodlo::KANALY as $nr => $kanal): ?><a href="<?= htmlspecialchars($adres(100, 1, (string) $nr)) ?>"<?= (string) $nr === $k ? ' class="tu"' : '' ?>><?= $kanal['nazwa'] ?></a><?php endforeach ?></nav>
<form><input type="hidden" name="k" value="<?= $k ?>">
<label>Strona <input name="s" value="<?= $s ?>" inputmode="numeric" pattern="[1-8][0-9][0-9]" autofocus></label> <button>Pokaż</button></form>
<nav>
<a href="<?= htmlspecialchars($adres($poprzednia)) ?>">← <?= $poprzednia ?></a>
<a href="<?= htmlspecialchars($adres($nastepna)) ?>"><?= $nastepna ?> →</a>
Podstrona <?= $p ?>/<?= $podstron ?>&nbsp;
<a href="<?= htmlspecialchars($adres($s, $p > 1 ? $p - 1 : $podstron)) ?>">−</a>
<a href="<?= htmlspecialchars($adres($s, $p < $podstron ? $p + 1 : 1)) ?>">+</a>
</nav>
<div class="obrazy">
<figure><figcaption>Z pakietu dla C128 (640×216)</figcaption><img alt="Podgląd C128" src="data:image/png;base64,<?= $obraz ?>"></figure>
<?php if ($w['png'] !== ''): ?><figure><figcaption>Oryginał nadawcy</figcaption><img alt="Oryginał" src="data:image/png;base64,<?= base64_encode($w['png']) ?>"></figure><?php endif ?>
</div>
<details><summary>Rozpoznany tekst</summary><pre><?= htmlspecialchars(implode("\n", $w['tekst'])) ?></pre></details>
<?php foreach ($w['uwagi'] ?? [] as $uwaga): ?><p>Uwaga: <?= htmlspecialchars($uwaga) ?></p><?php endforeach ?>
<?php if ($w['uproszczone']): ?><p>Pola uproszczone z braku miejsca w zestawie znaków: <?= $w['uproszczone'] ?></p><?php endif ?>
</body>
</html>
