<?php
// Asks the connection of the Exponential kernel which database it uses.
require_once 'autoload.php';
$db = eZDB::instance();
$name = $db->databaseName();
$rows = $db->arrayQuery(stripos($name, 'sqlite') !== false ? 'SELECT sqlite_version() AS v' : 'SELECT version() AS v');
echo "\nKERNELDB ", get_class($db), ' ', $name, ' ', $rows[0]['v'] ?? 'no answer', "\n";
