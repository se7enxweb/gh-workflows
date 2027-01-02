<?php
// Every sample goes through the converter service of the project; the output is stored by name.
require 'vendor/autoload.php'; if (file_exists('app/AppKernel.php')) { require_once 'app/AppKernel.php'; }
$k = new AppKernel('prod', false); $k->boot(); $s = $k->getContainer()->get('trial.html5'); $out = [];
foreach (glob($argv[1].'/*.xml') as $f) {
    $x = new DOMDocument(); $n = basename($f);
    if (!@$x->loadXML(file_get_contents($f) ?: ' ')) { $out[$n] = 'cannot be read as XML'; continue; }
    try { $out[$n] = (string) $s->convert($x); } catch (Throwable $e) { $out[$n] = 'ERROR '.get_class($e).': '.substr($e->getMessage(), 0, 200); }
}
file_put_contents($argv[2], json_encode($out, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_PARTIAL_OUTPUT_ON_ERROR));
