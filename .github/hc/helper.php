<?php
// helper.php pick|client|pool: looks into a project of the 1.0 or 2.5 generation (run in its folder)
error_reporting(E_ALL & ~E_DEPRECATED & ~E_USER_DEPRECATED);
require getcwd().'/vendor/autoload.php';
$k = new AppKernel('prod', false); $k->boot(); $c = $k->getContainer();
if ($argv[1] === 'pick') {
    $r = $c->get('ezpublish.api.repository');
    $r->sudo(function () use ($r) {
        $q = new eZ\Publish\API\Repository\Values\Content\LocationQuery(['limit' => 400]);
        $q->filter = new eZ\Publish\API\Repository\Values\Content\Query\Criterion\LogicalAnd([new eZ\Publish\API\Repository\Values\Content\Query\Criterion\Subtree('/1/2/'), new eZ\Publish\API\Repository\Values\Content\Query\Criterion\Visibility(0)]);
        foreach ($r->getSearchService()->findLocations($q)->searchHits as $h) {
            $l = $h->valueObject; $o = $r->getContentService()->loadContent($l->contentInfo->id); $t = $r->getContentTypeService()->loadContentType($l->contentInfo->contentTypeId);
            foreach ($t->getFieldDefinitions() as $d) {
                if ($d->fieldTypeIdentifier === 'ezstring' && ($v = trim((string) $o->getFieldValue($d->identifier))) !== '' && strlen($v) > 8) {
                    try { $u = $r->getURLAliasService()->reverseLookup($l)->path; } catch (Throwable $e) { continue 2; }
                    echo implode("\t", [$o->id, $l->id, $u, $d->identifier, $t->identifier, $l->contentInfo->mainLanguageCode, $v]), "\n"; break;
                }
            }
        }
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
