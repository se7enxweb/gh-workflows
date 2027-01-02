<?php
// helper.php pick|client|pool: looks into a project of the 1.0 or 2.5 generation (run in its folder)
ini_set('display_errors', 'stderr'); error_reporting(E_ALL & ~E_DEPRECATED & ~E_USER_DEPRECATED);
require getcwd().'/vendor/autoload.php';
$k = new AppKernel('prod', false); $k->boot(); $c = $k->getContainer();
if ($argv[1] === 'pick') {
    $r = $c->get('ezpublish.api.repository');
    $r->sudo(function () use ($r) {
        $q = new eZ\Publish\API\Repository\Values\Content\LocationQuery(['limit' => 400]);
        $q->filter = new eZ\Publish\API\Repository\Values\Content\Query\Criterion\LogicalAnd([new eZ\Publish\API\Repository\Values\Content\Query\Criterion\Subtree('/1/2/'), new eZ\Publish\API\Repository\Values\Content\Query\Criterion\Visibility(0)]);
        $hits = $r->getSearchService()->findLocations($q)->searchHits; fwrite(STDERR, count($hits)." visible locations\n"); $bad = 0; $first = $later = [];
        foreach ($hits as $h) {
            $l = $h->valueObject; $o = $r->getContentService()->loadContent($l->contentInfo->id); $t = $r->getContentTypeService()->loadContentType($l->contentInfo->contentTypeId);
            try { $u = $r->getURLAliasService()->reverseLookup($l, null, true)->path; } catch (Throwable $e) { if (!$bad++) { fwrite(STDERR, get_class($e).' '.$e->getMessage()."\n"); } continue; }
            $w = explode('/', trim($u, '/')); // a site can start below the root: every tail of the address
            foreach ($t->getFieldDefinitions() as $d) {
                if (in_array($d->fieldTypeIdentifier, ['ezstring', 'eztext'], true) && !preg_match('/[\n\t&<>"\']/', $v = trim((string) $o->getFieldValue($d->identifier))) && strlen($v) > 8) {
                    for ($i = 0; $i < count($w); ++$i) { $line = implode("\t", [$o->id, $l->id, '/'.implode('/', array_slice($w, $i)), $d->identifier, $t->identifier, $l->contentInfo->mainLanguageCode, $v])."\n";
                    // a field that makes the name also makes the address: only when there is no other
                    if (strpos($t->nameSchema.$t->urlAliasSchema, '<'.$d->identifier) === false && !preg_match('/[<|]'.preg_quote($d->identifier).'[>|]/', $t->nameSchema.$t->urlAliasSchema)) { $first[] = $line; } else { $later[] = $line; } }
                }
            }
        }
        fwrite(STDERR, "without address: $bad\n"); echo implode('', $first), implode('', $later);
    });
} elseif ($argv[1] === 'client') {
    $p = $c->get('fos_http_cache.proxy_client.varnish'); echo 'service: ', get_class($p), "\n";
    if (method_exists($p, 'initializeProxy')) { $p->initializeProxy(); $p = $p->getWrappedValueHolderValue(); echo 'behind it: ', get_class($p), "\n"; }
    foreach (['client', 'sendWithCurl', 'servers'] as $n) {
        if (!property_exists('FOS\HttpCache\ProxyClient\AbstractProxyClient', $n)) { echo "$n: no such property\n"; continue; }
        $x = new ReflectionProperty('FOS\HttpCache\ProxyClient\AbstractProxyClient', $n); $x->setAccessible(true); $v = $x->getValue($p);
        echo "$n: ", is_object($v) ? get_class($v) : json_encode($v, JSON_UNESCAPED_SLASHES), "\n";
    }
}
