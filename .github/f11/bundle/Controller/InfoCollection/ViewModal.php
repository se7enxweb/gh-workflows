<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\Controller\InfoCollection;

use Netgen\Bundle\SiteBundle\Controller\Controller;
use Netgen\Bundle\SiteBundle\InfoCollection\ContentLoader;
use Netgen\Bundle\SiteBundle\InfoCollection\ContentRenderer;
use Netgen\Bundle\SiteBundle\InfoCollection\RefererResolver;
use Symfony\Component\HttpFoundation\Response;

/**
 * Returns a form for a pop-up window.
 */
final class ViewModal extends Controller
{
    /**
     * @var \Netgen\Bundle\SiteBundle\InfoCollection\ContentLoader
     */
    private $contentLoader;

    /**
     * @var \Netgen\Bundle\SiteBundle\InfoCollection\ContentRenderer
     */
    private $contentRenderer;

    /**
     * @var \Netgen\Bundle\SiteBundle\InfoCollection\RefererResolver
     */
    private $refererResolver;

    public function __construct(
        ContentLoader $contentLoader,
        ContentRenderer $contentRenderer,
        RefererResolver $refererResolver
    ) {
        $this->contentLoader = $contentLoader;
        $this->contentRenderer = $contentRenderer;
        $this->refererResolver = $refererResolver;
    }

    public function __invoke(int $formContentId, ?int $refererLocationId = null): Response
    {
        $response = new Response(
            $this->contentRenderer->renderContent(
                $this->contentLoader->loadForm($formContentId),
                'modal',
                [
                    'params' => [
                        'referer' => $this->refererResolver->getReferer($refererLocationId),
                        'refererLocationId' => $refererLocationId,
                    ],
                ]
            )
        );

        return $response->setPrivate();
    }
}
