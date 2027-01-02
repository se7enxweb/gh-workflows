<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\Controller;

use Netgen\Bundle\SiteBundle\InfoCollection\ContentLoader;
use Netgen\Bundle\SiteBundle\InfoCollection\ContentRenderer;
use Symfony\Component\HttpFoundation\Response;

/**
 * Returns content for a pop-up window.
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

    public function __construct(ContentLoader $contentLoader, ContentRenderer $contentRenderer)
    {
        $this->contentLoader = $contentLoader;
        $this->contentRenderer = $contentRenderer;
    }

    public function __invoke(int $contentId): Response
    {
        $response = new Response(
            $this->contentRenderer->renderContent($this->contentLoader->loadContent($contentId), 'modal')
        );

        return $response->setPrivate();
    }
}
