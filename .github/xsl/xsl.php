<?php
// Renders one XML text with the stylesheets that the installed package names in its own settings.
$p = getcwd(); require "$p/vendor/autoload.php";
$d = null; foreach (['se7enxweb', 'ezsystems'] as $n) { if (is_dir("$p/vendor/$n/ezplatform-xmltext-fieldtype")) { $d = "$p/vendor/$n/ezplatform-xmltext-fieldtype"; echo "installed in vendor/$n\n"; } }
$real = function ($s) use ($p) { return strtr($s, ['%kernel.root_dir%' => "$p/app", '%kernel.project_dir%' => $p]); };
$y = function ($f) use ($d) { return Symfony\Component\Yaml\Yaml::parseFile("$d/bundle/Resources/config/$f", Symfony\Component\Yaml\Yaml::PARSE_CUSTOM_TAGS)['parameters']; };
$main = $real($y('fieldtype_services.yml')['ezpublish.fieldType.ezxmltext.converter.html5.resources']); $custom = $y('default_settings.yml')['ezsettings.default.fieldtypes.ezxml.custom_xsl'];
foreach ($custom as $i => $c) { $custom[$i]['path'] = $real($c['path']); }
foreach (array_merge([$main], array_column($custom, 'path')) as $f) { echo (file_exists($f) ? 'there:   ' : 'MISSING: ').str_replace("$p/", '', $f)."\n"; }
$x = new DOMDocument(); $x->loadXML('<?xml version="1.0" encoding="utf-8"?><section xmlns:image="http://ez.no/namespaces/ezpublish3/image/" xmlns:xhtml="http://ez.no/namespaces/ezpublish3/xhtml/" xmlns:custom="http://ez.no/namespaces/ezpublish3/custom/"><section><header>Trial</header><paragraph>One <strong>bold</strong> <emphasize>word</emphasize></paragraph><paragraph><ul><li><paragraph>first</paragraph></li></ul></paragraph></section></section>');
set_error_handler(function ($n, $m) { static $s = []; if (!isset($s[$m]) && count($s) < 4) { $s[$m] = 1; echo 'says: '.substr($m, 0, 160)."\n"; } return true; });
try { $h = (new eZ\Publish\Core\FieldType\XmlText\Converter\Html5($main, $custom, []))->convert($x); echo 'RENDERED: '.trim(preg_replace('/\s+/', ' ', $h))."\n"; } catch (Throwable $e) { echo 'ERROR: '.get_class($e).': '.str_replace("$p/", '', $e->getMessage())."\n"; }
