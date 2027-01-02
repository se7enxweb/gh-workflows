<?php
// Compares the tables and columns of a database with the schema of the kernel. Arguments: schema file, list "table column type".
include $argv[1];
unset($schema['_info']);
$has = [];
foreach (file($argv[2], FILE_IGNORE_NEW_LINES) as $line) {
    $p = preg_split('/\s+/', strtolower(trim($line)), 3);
    if (count($p) >= 2) { $has[$p[0]][$p[1]] = $p[2] ?? ''; }
}
$group = function ($t) { return preg_match('/int|serial|auto_inc/', $t) ? 'number' : (preg_match('/char|text|clob/', $t) ? 'text' : (preg_match('/float|double|real|dec|numeric/', $t) ? 'fraction' : $t)); };
$tables = $columns = $n = 0; $notes = [];
foreach ($schema as $table => $d) {
    if (!isset($has[$table])) { echo "MISSING table $table\n"; $tables++; continue; }
    foreach ($d['fields'] as $name => $f) {
        $n++;
        if (!isset($has[$table][$name])) { echo "MISSING column $table.$name\n"; $columns++; continue; }
        $is = $has[$table][$name];
        $want = $f['type'];
        if ($group($is) !== $group($want)) { $notes[] = "$table.$name is $is, kernel $want"; }
        elseif ($want === 'varchar' && preg_match('/\((\d+)\)/', $is, $m) && (int) $m[1] < (int) $f['length']) { $notes[] = "$table.$name has $m[1] characters, kernel {$f['length']}"; }
    }
}
echo count($schema), " tables and $n columns of the kernel compared: $tables tables and $columns columns missing, ", count($notes), " in another form\n";
foreach (array_slice($notes, 0, 15) as $x) { echo "other form: $x\n"; }
exit($tables + $columns ? 1 : 0);
