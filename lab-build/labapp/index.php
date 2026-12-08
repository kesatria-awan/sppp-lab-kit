<?php
// SPPP training lab app: a tiny port-cargo order list read from a data file (no database).
require __DIR__ . '/config.php';
$rows = []; $err = '';
$fh = is_readable(DATA_FILE) ? @fopen(DATA_FILE, 'r') : false;
if (!$fh) {
  $err = 'Cannot read the orders data file.';
  error_log('labapp: cannot read data file ' . DATA_FILE);
} else {
  $head = fgetcsv($fh, 0, ',', '"', '');
  while (($r = fgetcsv($fh, 0, ',', '"', '')) !== false) { if ($head && count($r) === count($head)) $rows[] = array_combine($head, $r); }
  fclose($fh);
  if (!$rows) { $err = 'The orders data file is empty or damaged.'; error_log('labapp: no orders in ' . DATA_FILE); }
}
$freeGb = @disk_free_space(__DIR__) / 1073741824;
?><!doctype html><html><head><meta charset="utf-8"><title>Lab App - <?= APP_NAME ?></title>
<style>body{font-family:Segoe UI,Arial,sans-serif;margin:2rem;background:#fbfaf7;color:#141414}h1{border-left:6px solid #F2B705;padding-left:.6rem}
table{border-collapse:collapse;width:100%;background:#fff}th{background:#141414;color:#fff;text-align:left}th,td{padding:.4rem .6rem;border-bottom:1px solid #e7e2d6}
.err{background:#fdeaea;border:1px solid #d1373b;padding:1rem;border-radius:8px}.warn{background:#fff1d6;border:1px solid #F2B705;padding:1rem;border-radius:8px;margin-bottom:1rem}.ok{color:#2e9b4f}img{height:60px;margin:.3rem;border:1px solid #ddd}</style></head><body>
<h1>Lab App: <?= APP_NAME ?></h1>
<?php if ($freeGb && $freeGb < LOW_DISK_GB): ?>
  <div class="warn"><b>Warning: low disk space on this server.</b> <?= number_format($freeGb, 2) ?> GB free.</div>
<?php endif; ?>
<?php if ($err): http_response_code(500); ?>
  <div class="err"><b>Error: <?= htmlspecialchars($err) ?></b><br>Check config.php, the data folder and the disk. The PHP error log has the details.</div>
<?php else: ?>
  <p class="ok"><?= count($rows) ?> orders loaded from the data file · server <?= htmlspecialchars(gethostname()) ?> · PHP <?= PHP_VERSION ?></p>
  <table><tr><th>#</th><th>Customer</th><th>Vessel</th><th>Container</th><th>Status</th><th>Created</th></tr>
  <?php foreach (array_slice(array_reverse($rows), 0, 20) as $o): ?><tr><td><?= (int)$o['id'] ?></td><td><?= htmlspecialchars($o['customer']) ?></td><td><?= htmlspecialchars($o['vessel']) ?></td><td><?= htmlspecialchars($o['container_no']) ?></td><td><?= htmlspecialchars($o['status']) ?></td><td><?= htmlspecialchars($o['created_at']) ?></td></tr><?php endforeach; ?>
  </table>
<?php endif; ?>
<h2>Uploaded documents (uploads/2026)</h2>
<?php $files = glob(__DIR__ . '/uploads/2026/*.{png,jpg,svg}', GLOB_BRACE) ?: [];
if (!$files) echo '<div class="err">No uploaded files found. (Lab 5: restore the uploads folder from your backup.)</div>';
foreach ($files as $f) echo '<img src="uploads/2026/' . basename($f) . '" alt="' . basename($f) . '">'; ?>
</body></html>
